import AppKit
import ApplicationServices

/// Records which window has focus, continuously, from launch.
///
/// Sources: app activation (NSWorkspace), AXObserver on the frontmost app (focused window
/// and title changes) and a 2 s poll as a safety net. Focus stops counting on sleep, lock,
/// screensaver and after 5 minutes without input.
@MainActor
final class ActivityTracker {
    struct Target {
        let windowID: UUID
        let element: AXUIElement
        let pid: pid_t
        let bundleID: String
        let appName: String
        let title: String
        let document: String?
    }

    static let pollInterval: TimeInterval = 2
    static let idleThreshold: TimeInterval = 5 * 60
    /// Shorter focus periods (passing through while ⌘Tabbing) aren't recorded.
    static let minimumDuration: TimeInterval = 1

    /// Apps that must not be recorded, or even observed (exclusions).
    var shouldIgnore: (_ bundleID: String?) -> Bool = { _ in false }

    private let registry: WindowRegistry
    private let store: FocusLogStore
    private(set) var intervals: [FocusInterval] = []
    private var open: (target: Target, start: Date)?

    private var observer: AXObserver?
    private var observedPID: pid_t?
    private var observedWindow: AXUIElement?
    private var pollTimer: Timer?
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    private var suspensions: Set<String> = []
    private var isIdle = false

    init(registry: WindowRegistry, store: FocusLogStore) {
        self.registry = registry
        self.store = store
    }

    // MARK: - Lifecycle

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { $0.refresh() }
        observe(workspace, NSWorkspace.didTerminateApplicationNotification) { tracker, pid in
            if let pid { tracker.applicationTerminated(pid: pid) }
        }

        let pairs: [(NotificationCenter, Notification.Name, Notification.Name, String)] = [
            (workspace, NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, "sleep"),
            (workspace, NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "screens"),
            (workspace, NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, "session"),
            (DistributedNotificationCenter.default(), .init("com.apple.screenIsLocked"), .init("com.apple.screenIsUnlocked"), "lock"),
            (DistributedNotificationCenter.default(), .init("com.apple.screensaver.didstart"), .init("com.apple.screensaver.didstop"), "screensaver"),
        ]
        for (center, begin, end, reason) in pairs {
            observe(center, begin) { $0.suspend(reason) }
            observe(center, end) { $0.resume(reason) }
        }

        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer

        refresh()
    }

    // MARK: - Queries

    /// Focus per window since launch, including the period in progress.
    func focusSummary(now: Date = .now) -> [UUID: WindowFocus] {
        var all = intervals
        if let open {
            all.append(makeInterval(open.target, start: open.start, end: now))
        }
        return FocusStats.summarize(all)
    }

    /// Drops an app's history from memory and from the log (after it gets excluded).
    func forgetHistory(bundleID: String) async {
        let id = bundleID.lowercased()
        intervals.removeAll { $0.bundleID.lowercased() == id }
        if open?.target.bundleID.lowercased() == id { open = nil }
        do {
            try await store.removeEntries(bundleID: bundleID)
        } catch {
            Log.tracker.error("could not remove an app's history: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// Drops a window's history from memory and from the log (after it gets hidden from its card).
    func forgetHistory(windowID: UUID) async {
        intervals.removeAll { $0.windowID == windowID }
        if open?.target.windowID == windowID { open = nil }
        do {
            try await store.removeEntries(windowID: windowID)
        } catch {
            Log.tracker.error("could not remove a window's history: \(error.localizedDescription, privacy: .private)")
        }
    }

    func deleteAllHistory() async {
        intervals.removeAll()
        if let current = open {
            open = (current.target, .now)
        }
        do {
            try await store.deleteAll()
        } catch {
            Log.tracker.error("could not delete the focus log: \(error.localizedDescription, privacy: .private)")
        }
    }

    // MARK: - Focus detection

    func refresh(now: Date = .now) {
        guard suspensions.isEmpty, !isIdle else { return }
        let target = currentTarget()
        if let open, let target, open.target.windowID == target.windowID {
            // Same window, maybe a new title (another tab, a page loading, a counter): the period goes on and
            // keeps the latest title. Ending it here would drop the focus time of windows whose title changes
            // more than once a second, since periods under `minimumDuration` aren't recorded.
            self.open?.target = target
            return
        }
        closeOpen(at: now)
        if let target {
            open = (target, now)
        }
    }

    private func tick() {
        let idleSeconds = IdleMonitor.secondsSinceLastInput()
        if idleSeconds >= Self.idleThreshold {
            if !isIdle {
                isIdle = true
                // Focus ended when input stopped, not when we noticed.
                closeOpen(at: Date.now.addingTimeInterval(-idleSeconds))
            }
            return
        }
        isIdle = false
        refresh()
    }

    private func currentTarget() -> Target? {
        guard AXIsProcessTrusted(),
              let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              // Excluded apps aren't observed or read at all, not just left out of the log.
              !shouldIgnore(app.bundleIdentifier)
        else {
            detachObserver()
            return nil
        }
        let pid = app.processIdentifier
        let window = AX.focusedWindow(ofAppWithPID: pid)
        attachObserver(pid: pid, window: window)

        guard let window else { return nil }
        // Windows hidden from their card aren't recorded; their title isn't even read.
        let windowID = registry.id(for: window, pid: pid)
        guard !registry.isHidden(windowID) else { return nil }

        return Target(
            windowID: windowID,
            element: window,
            pid: pid,
            bundleID: app.bundleIdentifier ?? "",
            appName: app.localizedName ?? app.bundleIdentifier ?? "Unknown",
            title: AX.string(window, kAXTitleAttribute) ?? "",
            document: AX.string(window, kAXDocumentAttribute)
        )
    }

    private func closeOpen(at end: Date) {
        guard let current = open else { return }
        open = nil
        let interval = makeInterval(current.target, start: current.start, end: max(end, current.start))
        guard interval.duration >= Self.minimumDuration else { return }
        intervals.append(interval)
        let store = self.store
        Task.detached(priority: .utility) {
            do { try await store.append(interval) } catch { Log.tracker.error("could not write the focus log: \(error.localizedDescription, privacy: .private)") }
        }
    }

    private func makeInterval(_ target: Target, start: Date, end: Date) -> FocusInterval {
        FocusInterval(
            windowID: target.windowID,
            bundleID: target.bundleID,
            appName: target.appName,
            pid: target.pid,
            title: target.title,
            document: target.document,
            start: start,
            end: end
        )
    }

    // MARK: - Suspension

    /// Stops counting focus (and ends the current period) until every reason is resumed.
    /// Used for sleep, lock, screensaver — and while the bird's-eye view is open.
    func suspend(_ reason: String) {
        if suspensions.isEmpty { closeOpen(at: .now) }
        suspensions.insert(reason)
    }

    func resume(_ reason: String) {
        suspensions.remove(reason)
        if suspensions.isEmpty { refresh() }
    }

    private func applicationTerminated(pid: pid_t) {
        if open?.target.pid == pid { closeOpen(at: .now) }
        if observedPID == pid { detachObserver() }
        registry.forget(pid: pid)
    }

    // MARK: - AXObserver

    private func attachObserver(pid: pid_t, window: AXUIElement?) {
        if observedPID != pid {
            detachObserver()
            var created: AXObserver?
            let result = AXObserverCreate(pid, { _, _, _, refcon in
                guard let refcon else { return }
                let tracker = Unmanaged<ActivityTracker>.fromOpaque(refcon).takeUnretainedValue()
                MainActor.assumeIsolated { tracker.refresh() }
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

    private func detachObserver() {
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

    // MARK: - Notifications

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ handler: @escaping @MainActor (ActivityTracker) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                handler(self)
            }
        }
        tokens.append((center, token))
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ handler: @escaping @MainActor (ActivityTracker, pid_t?) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
            let pid = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated {
                guard let self else { return }
                handler(self, pid)
            }
        }
        tokens.append((center, token))
    }
}
