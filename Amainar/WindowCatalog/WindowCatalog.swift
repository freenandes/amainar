import AppKit
import ApplicationServices
@preconcurrency import ScreenCaptureKit

/// A window as it exists right now.
struct CatalogWindow: Identifiable {
    let id: UUID
    /// Nil for windows only ScreenCaptureKit can see (a desktop not visited since Amainar started).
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
    /// Windows hidden from their card: never shown as cards or captured. Listed so they can be shown again,
    /// and so thumbnail matching can't hand their picture to another window.
    var hidden: [CatalogWindow] = []
}

/// Enumerates open windows of regular apps across desktops, using public APIs only:
/// - the current desktop and minimized windows, via AX;
/// - windows on other desktops that Amainar saw before (AX elements stay valid off-desktop);
/// - windows on desktops not visited since launch, via ScreenCaptureKit (no AX element).
@MainActor
final class WindowCatalog {
    /// Apps left alone entirely (exclusions).
    var shouldIgnore: (_ bundleID: String?) -> Bool = { _ in false }
    var privateWindows: PrivateWindows?

    let registry: WindowRegistry
    private static let minimumSize = CGSize(width: 80, height: 60)
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private var workspaceTokens: [NSObjectProtocol] = []

    init(registry: WindowRegistry) {
        self.registry = registry
    }

    /// AX only sees the current desktop, so Amainar remembers windows as you move between desktops
    /// and apps; they keep showing (and stay clickable) from anywhere.
    func startLearningWindows() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceTokens.append(center.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.learnVisibleWindows() }
        })
        workspaceTokens.append(center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let pid = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated {
                if let pid { self?.learnVisibleWindows(pid: pid) }
            }
        })
        learnVisibleWindows()
    }

    /// Remembers the windows visible right now, so they can be listed from other desktops later.
    /// - Parameter pid: only this app's windows; nil for every app.
    private func learnVisibleWindows(pid: pid_t? = nil) {
        guard AXIsProcessTrusted() else { return }
        for app in regularApps() where (pid == nil || app.processIdentifier == pid) && !shouldIgnore(app.bundleIdentifier) {
            for window in AX.standardWindows(ofAppWithPID: app.processIdentifier) {
                _ = registry.id(for: window, pid: app.processIdentifier)
            }
        }
    }

    func snapshot() -> CatalogSnapshot {
        guard AXIsProcessTrusted() else { return CatalogSnapshot() }
        registry.pruneDeadWindows()

        var windows: [CatalogWindow] = []
        var seen = Set<UUID>()
        for app in regularApps() where !shouldIgnore(app.bundleIdentifier) {
            for element in AX.standardWindows(ofAppWithPID: app.processIdentifier) {
                let id = registry.id(for: element, pid: app.processIdentifier)
                seen.insert(id)
                if let window = catalogWindow(element, id: id, app: app, onOtherDesktop: false) { windows.append(window) }
            }
        }

        for entry in registry.entries where !seen.contains(entry.id) {
            guard let app = NSRunningApplication(processIdentifier: entry.pid),
                  app.activationPolicy == .regular, !app.isTerminated,
                  !shouldIgnore(app.bundleIdentifier),
                  AX.isStandardWindow(entry.element)
            else { continue }
            if let window = catalogWindow(entry.element, id: entry.id, app: app, onOtherDesktop: true) { windows.append(window) }
        }
        windows.removeAll { privateWindows?.isPrivate($0.id, pid: $0.pid) == true }
        return CatalogSnapshot(
            windows: windows.filter { !registry.isHidden($0.id) },
            hidden: windows.filter { registry.isHidden($0.id) }
        )
    }

    /// Windows on desktops not visited since Amainar started: only ScreenCaptureKit lists them.
    /// `hidden` are the ones hidden from their card.
    func screenCaptureOnlyWindows(in content: SCShareableContent, claimed: Set<CGWindowID>) -> (shown: [CatalogWindow], hidden: [CatalogWindow]) {
        registry.retainHiddenScreenCaptureWindows(Set(content.windows.map(\.windowID)))
        var result: (shown: [CatalogWindow], hidden: [CatalogWindow]) = ([], [])
        var kept = Set<CGWindowID>()
        for window in content.windows
        where window.windowLayer == 0 && !window.isOnScreen && window.isActive && !claimed.contains(window.windowID) {
            guard let pid = window.owningApplication?.processID, pid != ownPID,
                  let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
                  let title = window.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
                  window.frame.width >= Self.minimumSize.width, window.frame.height >= Self.minimumSize.height,
                  !shouldIgnore(app.bundleIdentifier),
                  privateWindows?.isPrivate(nil, pid: pid, title: title, frame: window.frame) != true
            else { continue }

            kept.insert(window.windowID)
            let catalogWindow = CatalogWindow(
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
            )
            if registry.isHidden(screenCaptureWindow: window.windowID) {
                result.hidden.append(catalogWindow)
            } else {
                result.shown.append(catalogWindow)
            }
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

    private func catalogWindow(_ element: AXUIElement, id: UUID, app: NSRunningApplication, onOtherDesktop: Bool) -> CatalogWindow? {
        guard let frame = AX.frame(element),
              frame.width >= Self.minimumSize.width, frame.height >= Self.minimumSize.height
        else { return nil }

        let title = AX.string(element, kAXTitleAttribute) ?? ""
        let isMinimized = AX.bool(element, kAXMinimizedAttribute) ?? false
        return CatalogWindow(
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
    }
}
