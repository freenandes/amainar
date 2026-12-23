import AppKit
import SwiftUI

/// The overlay's background: calm open water seen from above, drawn by Sea.metal.
/// The overlay builds this view each time it opens and tears it down when it closes, and it stands still behind the
/// lock screen, so the timeline only runs while the sea is on screen.
struct SeaBackground: View {
    // Knobs. Distances in points, times in seconds.
    /// One rise and fall of the broad swell under the waves.
    private static let swellPeriod: Float = 24
    /// Width of a patch of swell.
    private static let swellScale: Float = 900
    /// How far the swell's soft patches sink from the light color toward the deep one, 0…1.
    private static let swellRange: Float = 0.7
    /// Typical distance between wave crests: smaller is a tighter texture.
    private static let waveLength: Float = 22
    /// Seconds for one crest to pass a point: lower is faster. Longer waves travel a little faster, as at sea.
    private static let wavePeriod: Float = 4
    /// How much the waves catch the sky: the texture's contrast.
    private static let waveStrength: Float = 0.25
    /// How far the crests facing the light glint toward the highlight, 0…1.
    private static let glintStrength: Float = 0.3
    /// How far the frosted glass over the sea blurs the waves: short waves soften the most.
    private static let frostBlur: Float = 3
    /// How much the glass dims the sea toward the deep color, so text reads, 0…1.
    private static let frostVeil: Float = 0.55
    /// The glass's fixed fine grain, 0…1.
    private static let frostGrain: Float = 0
    /// Enough for crests to travel smoothly; lower saves energy but steps.
    private static let framesPerSecond: Double = 30
    /// The moment shown when the sea stands still; the animation starts from it too.
    private static let stillTime: Float = 7

    /// The icon's water hues, about 30% less saturated, so a full screen of them stays calm.
    private static let lightMode = Palette(
        deep: Color(red: 0x35 / 255, green: 0x69 / 255, blue: 0xAE / 255),
        light: Color(red: 0x3B / 255, green: 0x87 / 255, blue: 0xB6 / 255),
        highlight: Color(red: 0x54 / 255, green: 0xB6 / 255, blue: 0xBB / 255)
    )
    private static let darkMode = Palette(
        deep: Color(red: 0x1D / 255, green: 0x22 / 255, blue: 0x3E / 255),
        light: Color(red: 0x1D / 255, green: 0x3D / 255, blue: 0x7C / 255),
        highlight: Color(red: 0x0D / 255, green: 0x6E / 255, blue: 0xC9 / 255)
    )

    private struct Palette {
        let deep, light, highlight: Color
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The overlay's views are always dark, so the system's appearance comes from the app.
    @State private var appearance = NSApp.effectiveAppearance
    @State private var openedAt = Date.now
    @State private var isInSight = true

    var body: some View {
        let palette = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? Self.darkMode : Self.lightMode
        Group {
            if SeaMotion.animates(reduceMotion: reduceMotion, lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled) {
                TimelineView(.animation(minimumInterval: 1 / Self.framesPerSecond, paused: !isInSight)) { timeline in
                    water(palette, time: Self.stillTime + Float(timeline.date.timeIntervalSince(openedAt)))
                }
            } else {
                water(palette, time: Self.stillTime)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onReceive(NSApp.publisher(for: \.effectiveAppearance)) { appearance = $0 }
        // Looks at every panel: the one that changed may be another display's, closing as its monitor is unplugged.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { _ in
            isInSight = NSApp.windows.contains { $0 is OverlayPanel && $0.occlusionState.contains(.visible) }
        }
    }

    /// A shader that can't load draws nothing, so the deep color sits behind it.
    private func water(_ palette: Palette, time: Float) -> some View {
        Rectangle()
            .colorEffect(ShaderLibrary.sea(
                .float(time), .color(palette.deep), .color(palette.light), .color(palette.highlight),
                .float(Self.swellPeriod), .float(Self.swellScale), .float(Self.swellRange),
                .float(Self.waveLength), .float(Self.wavePeriod), .float(Self.waveStrength), .float(Self.glintStrength),
                .float(Self.frostBlur), .float(Self.frostVeil), .float(Self.frostGrain)
            ))
            .background(palette.deep)
    }
}
