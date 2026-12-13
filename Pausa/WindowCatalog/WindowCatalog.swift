import AppKit
import ApplicationServices
@preconcurrency import ScreenCaptureKit

/// A window as it exists right now.
struct CatalogWindow: Identifiable {
    let id: UUID
    /// Nil for windows only ScreenCaptureKit can see (a desktop not visited since Pausa started).
    let element: AXUIElement?
    let pid: pid_t
    let bundleID: String
    let appName: String
    let appIcon: NSImage?
    let title: String
    /// `kAXDocumentAttribute`, usually a file URL string.
    let document: String?
    /// Global, top-left origin (same space as `SCWindow.frame`).
    let frame: CGRect
    let isMinimized: Bool
    let isAppHidden: Bool
    let isOnOtherDesktop: Bool
    var screenCaptureWindowID: CGWindowID? = nil

    var matcherWindow: WindowMatcher.Window {
        WindowMatcher.Window(id: id, pid: pid, title: title, frame: frame,
                             expectedOnScreen: !(isMinimized || isAppHidden || isOnOtherDesktop))
    }
}

struct CatalogSnapshot {
    var windows: [CatalogWindow] = []
    /// Windows that must never be shown or captured (private browser windows). Kept only so
    /// thumbnail matching can't hand their picture to another window.
    var hidden: [WindowMatcher.Window] = []
}

/// Enumerates open windows of regular apps across desktops, using public APIs only:
/// - the current desktop and minimised windows, via AX;
/// - windows on other desktops that Pausa saw before (AX elements stay valid off-desktop);
/// - windows on desktops not visited since launch, via ScreenCaptureKit (no AX element).
@MainActor
final class WindowCatalog {
    var shouldIgnore: (_ bundleID: String?, _ windowTitle: String?) -> Bool = { _, _ in false }

    private let registry: WindowRegistry
    private static let minimumSize = CGSize(width: 80, height: 60)
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    init(registry: WindowRegistry) {
        self.registry = registry
    }

    /// Remembers the windows visible right now, so they can be listed from other desktops later.
    /// - Parameter pid: only this app's windows; nil for every app.
    func learnVisibleWindows(pid: pid_t? = nil) {
        guard AXIsProcessTrusted() else { return }
        for app in regularApps() where (pid == nil || app.processIdentifier == pid) && !shouldIgnore(app.bundleIdentifier, nil) {
            for window in AX.standardWindows(ofAppWithPID: app.processIdentifier) {
                _ = registry.id(for: window, pid: app.processIdentifier)
            }
        }
    }

    func snapshot() -> CatalogSnapshot {
        var result = CatalogSnapshot()
        guard AXIsProcessTrusted() else { return result }
        registry.pruneDeadWindows()

        var seen = Set<UUID>()
        for app in regularApps() where !shouldIgnore(app.bundleIdentifier, nil) {
            for window in AX.standardWindows(ofAppWithPID: app.processIdentifier) {
                let id = registry.id(for: window, pid: app.processIdentifier)
                seen.insert(id)
                add(window, id: id, app: app, onOtherDesktop: false, to: &result)
            }
        }

        for entry in registry.entries where !seen.contains(entry.id) {
            guard let app = NSRunningApplication(processIdentifier: entry.pid),
                  app.activationPolicy == .regular, !app.isTerminated,
                  !shouldIgnore(app.bundleIdentifier, nil),
                  AX.isStandardWindow(entry.element)
            else { continue }
            add(entry.element, id: entry.id, app: app, onOtherDesktop: true, to: &result)
        }
        return result
    }

    /// Windows on desktops not visited since Pausa started: only ScreenCaptureKit lists them.
    /// Browsers are left out, because their private windows can't be recognised without AX.
    func screenCaptureOnlyWindows(in content: SCShareableContent, claimed: Set<CGWindowID>) -> [CatalogWindow] {
        var result: [CatalogWindow] = []
        var kept = Set<CGWindowID>()
        for window in content.windows
        where window.windowLayer == 0 && !window.isOnScreen && window.isActive && !claimed.contains(window.windowID) {
            guard let pid = window.owningApplication?.processID, pid != ownPID,
                  let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
                  let title = window.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
                  window.frame.width >= Self.minimumSize.width, window.frame.height >= Self.minimumSize.height,
                  !ExclusionList.isBrowser(app.bundleIdentifier),
                  !shouldIgnore(app.bundleIdentifier, nil), !shouldIgnore(app.bundleIdentifier, title)
            else { continue }

            kept.insert(window.windowID)
            result.append(CatalogWindow(
                id: registry.id(forScreenCaptureWindow: window.windowID),
                element: nil,
                pid: pid,
                bundleID: app.bundleIdentifier ?? "",
                appName: app.localizedName ?? app.bundleIdentifier ?? "Unknown",
                appIcon: app.icon,
                title: title,
                document: nil,
                frame: window.frame,
                isMinimized: false,
                isAppHidden: app.isHidden,
                isOnOtherDesktop: true,
                screenCaptureWindowID: window.windowID
            ))
        }
        registry.retainScreenCaptureWindows(kept)
        return result
    }

    // MARK: - Private

    private func regularApps() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != ownPID
        }
    }

    private func add(_ element: AXUIElement, id: UUID, app: NSRunningApplication, onOtherDesktop: Bool, to result: inout CatalogSnapshot) {
        guard let frame = AX.frame(element),
              frame.width >= Self.minimumSize.width, frame.height >= Self.minimumSize.height
        else { return }

        let title = AX.string(element, kAXTitleAttribute) ?? ""
        let isMinimized = AX.bool(element, kAXMinimizedAttribute) ?? false
        let window = CatalogWindow(
            id: id,
            element: element,
            pid: app.processIdentifier,
            bundleID: app.bundleIdentifier ?? "",
            appName: app.localizedName ?? app.bundleIdentifier ?? "Unknown",
            appIcon: app.icon,
            title: title,
            document: AX.string(element, kAXDocumentAttribute),
            frame: frame,
            isMinimized: isMinimized,
            isAppHidden: app.isHidden,
            isOnOtherDesktop: onOtherDesktop && !isMinimized
        )
        if shouldIgnore(app.bundleIdentifier, title) {
            result.hidden.append(window.matcherWindow)
        } else {
            result.windows.append(window)
        }
    }
}
