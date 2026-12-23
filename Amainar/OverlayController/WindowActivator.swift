import AppKit
import ApplicationServices

/// Brings a specific window back to the front: un-minimize, raise, then activate its app.
/// For a window on another desktop, activating the app makes macOS switch to that desktop.
@MainActor
enum WindowActivator {
    static func bringToFront(_ window: CatalogWindow) {
        // An app that restarted while the view was open, as some do to update, is a new process.
        guard let app = NSRunningApplication(processIdentifier: window.pid) ?? .runningApplications(withBundleIdentifier: window.bundleID).first,
              !app.isTerminated else { return }
        if app.isHidden { app.unhide() }

        if let element = window.element, AX.isAlive(element) {
            if AX.bool(element, kAXMinimizedAttribute) == true {
                AX.set(element, kAXMinimizedAttribute, false)
            }
            raise(element)
            activate(app)
            // Some apps bring their own key window forward on activation, and switching
            // desktops takes a moment: raise again once things settle.
            let delays: [Duration] = window.isOnOtherDesktop ? [.milliseconds(80), .milliseconds(450)] : [.milliseconds(80)]
            Task { @MainActor in
                for delay in delays {
                    try? await Task.sleep(for: delay)
                    guard AX.isAlive(element) else { return }
                    raise(element)
                }
            }
        } else {
            // Only known from ScreenCaptureKit: activate the app, then find the window once
            // macOS has switched to its desktop and AX can see it.
            activate(app)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                if let element = findOnCurrentDesktop(window, pid: app.processIdentifier) { raise(element) }
            }
        }
    }

    private static func raise(_ element: AXUIElement) {
        AX.set(element, kAXMainAttribute, true)
        AX.perform(element, kAXRaiseAction)
    }

    private static func activate(_ app: NSRunningApplication) {
        if !app.activate(from: .current, options: []) {
            app.activate(options: [])
        }
    }

    private static func findOnCurrentDesktop(_ target: CatalogWindow, pid: pid_t) -> AXUIElement? {
        let elements = AX.standardWindows(ofAppWithPID: pid)
        let windows: [(UUID, AXUIElement, WindowMatcher.Window)] = elements.compactMap { element in
            guard let frame = AX.frame(element) else { return nil }
            let id = UUID()
            return (id, element, .init(id: id, pid: pid, title: AX.string(element, kAXTitleAttribute) ?? "", frame: frame))
        }
        let result = WindowMatcher.match(
            windows.map(\.2),
            to: [.init(windowID: 1, pid: pid, title: target.title, frame: target.frame)]
        )
        guard let matchedID = result.matches.first?.key else { return nil }
        return windows.first { $0.0 == matchedID }?.1
    }
}
