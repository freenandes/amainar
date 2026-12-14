import CoreGraphics
import Foundation
@preconcurrency import ScreenCaptureKit

/// Window thumbnails via ScreenCaptureKit (captures covered windows too).
/// Captures happen only while the bird's-eye view opens — never in the background, since macOS shows
/// its screen-recording indicator on every capture. Kept in memory only; never written to disk.
@MainActor
final class Thumbnails {
    nonisolated static let maxPixelWidth: CGFloat = 640

    private var cache: [UUID: CGImage] = [:]

    /// Never prompts; the prompt belongs to onboarding.
    var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    func cachedImages(for ids: [UUID]) -> [UUID: CGImage] {
        cache.filter { ids.contains($0.key) }
    }

    func retainOnly(_ ids: Set<UUID>) {
        cache = cache.filter { ids.contains($0.key) }
    }

    func remove(_ id: UUID) {
        cache[id] = nil
    }

    func removeAll() {
        cache.removeAll()
    }

    /// Lists windows on every desktop. Doesn't capture anything (no recording indicator).
    func shareableContent() async -> SCShareableContent? {
        guard hasPermission else { return nil }
        return try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
    }

    /// Pairs catalog windows with their screen-capture windows. `hidden` windows claim theirs and get none;
    /// `hiddenWindowIDs` (hidden while only ScreenCaptureKit saw them) go to no one.
    static func resolve(
        _ windows: [WindowMatcher.Window],
        hidden: [WindowMatcher.Window],
        hiddenWindowIDs: Set<CGWindowID> = [],
        in content: SCShareableContent
    ) -> (targets: [UUID: SCWindow], claimed: Set<CGWindowID>) {
        let scWindows = content.windows.filter { $0.windowLayer == 0 && !hiddenWindowIDs.contains($0.windowID) }
        let result = WindowMatcher.match(
            windows,
            hidden: hidden,
            to: scWindows.map {
                .init(windowID: $0.windowID, pid: $0.owningApplication?.processID ?? -1,
                      title: $0.title ?? "", frame: $0.frame, isOnScreen: $0.isOnScreen)
            }
        )
        let byID = Dictionary(scWindows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
        return (result.matches.compactMapValues { byID[$0] }, result.claimed)
    }

    /// Captures thumbnails, calling `update` as each one arrives. Off-screen windows (minimized,
    /// other desktops) may come back blank; those keep their last cached thumbnail instead.
    func capture(_ targets: [UUID: SCWindow], update: @escaping @MainActor (UUID, CGImage) -> Void) async {
        await withTaskGroup(of: (UUID, CGImage?).self) { group in
            for (id, scWindow) in targets {
                group.addTask {
                    guard let image = await Self.capture(scWindow) else { return (id, nil) }
                    if !scWindow.isOnScreen && Self.looksBlank(image) { return (id, nil) }
                    return (id, image)
                }
            }
            for await (id, image) in group {
                guard let image, !Task.isCancelled else { continue }
                cache[id] = image
                update(id, image)
            }
        }
    }

    nonisolated private static func capture(_ window: SCWindow) async -> CGImage? {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let pixelScale = CGFloat(filter.pointPixelScale)
        let fullSize = CGSize(width: filter.contentRect.width * pixelScale, height: filter.contentRect.height * pixelScale)
        guard fullSize.width > 0, fullSize.height > 0 else { return nil }
        let scale = min(1, maxPixelWidth / fullSize.width)

        let config = SCStreamConfiguration()
        config.width = max(1, Int(fullSize.width * scale))
        config.height = max(1, Int(fullSize.height * scale))
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    /// True when the image is fully transparent or a single flat color.
    nonisolated static func looksBlank(_ image: CGImage) -> Bool {
        let side = 8
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return false }

        var maxAlpha: UInt8 = 0
        var minLuma = Int.max, maxLuma = Int.min
        for i in stride(from: 0, to: pixels.count, by: 4) {
            maxAlpha = max(maxAlpha, pixels[i + 3])
            let luma = Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2])
            minLuma = min(minLuma, luma)
            maxLuma = max(maxLuma, luma)
        }
        return maxAlpha < 8 || maxLuma - minLuma < 6
    }
}
