import ApplicationServices

/// Watches one app through an AXObserver: a change of focused or main window, and of the focused window's
/// title, calls `onChange`. The 2 s poll catches anything it misses.
@MainActor
final class FocusObserver {
    private let onChange: () -> Void
    private var observer: AXObserver?
    private var observedPID: pid_t?
    private var observedWindow: AXUIElement?

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    /// Watches the app `pid`, and `window`'s title. Switching app starts over.
    func watch(pid: pid_t, window: AXUIElement?) {
        if observedPID != pid {
            stop()
            var created: AXObserver?
            let result = AXObserverCreate(pid, { _, _, _, refcon in
                guard let refcon else { return }
                let focusObserver = Unmanaged<FocusObserver>.fromOpaque(refcon).takeUnretainedValue()
                MainActor.assumeIsolated { focusObserver.onChange() }
            }, &created)
            guard result == .success, let created else { return }

            let app = AX.application(pid: pid)
            for name in [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification] {
                AXObserverAddNotification(created, app, name as CFString, refcon)
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
            observer = created
            observedPID = pid
        }

        guard let observer else { return }
        let sameWindow = switch (observedWindow, window) {
        case let (old?, new?): CFEqual(old, new)
        case (nil, nil): true
        default: false
        }
        guard !sameWindow else { return }
        if let old = observedWindow {
            AXObserverRemoveNotification(observer, old, kAXTitleChangedNotification as CFString)
        }
        if let window {
            AXObserverAddNotification(observer, window, kAXTitleChangedNotification as CFString, refcon)
        }
        observedWindow = window
    }

    /// Stops watching; given `pid`, only if that's the app watched.
    func stop(pid: pid_t? = nil) {
        if let pid, pid != observedPID { return }
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        observedPID = nil
        observedWindow = nil
    }

    private var refcon: UnsafeMutableRawPointer {
        Unmanaged.passUnretained(self).toOpaque()
    }
}
