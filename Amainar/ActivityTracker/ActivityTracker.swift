import AppKit
import ApplicationServices

/// Records which window has focus, continuously, from launch, and keeps the windows in focus: the window you
/// were last in on each desktop.
///
/// Sources: app activation (NSWorkspace), AXObserver on the frontmost app (focused window
/// and title changes) and a 2 s poll as a safety net. Focus stops counting on sleep, lock,
/// screensaver and after 5 minutes without input.
@MainActor
final class ActivityTracker {
    /// The window in focus and its period so far; the period's `end` is set when it ends.
    private typealias Focus = (element: AXUIElement, period: FocusInterval)

    static let pollInterval: TimeInterval = 2
    static let idleThreshold: TimeInterval = 5 * 60
    /// Shorter focus periods (passing through while ⌘Tabbing) aren't recorded.
    static let minimumDuration: TimeInterval = 1

    /// Apps that must not be recorded, or even observed (exclusions).
    var shouldIgnore: (_ bundleID: String?) -> Bool = { _ in false }
    var privateWindows: PrivateWindows?

    let history: FocusHistory
    private let registry: WindowRegistry
    private var open: Focus?
    /// The window you were last in on each desktop (`WindowsInFocus`). Amainar coming forward, when you click its
    /// menu bar icon, isn't a window: it leaves them as they were.
    private(set) var windowsInFocus: Set<UUID> = []

    private lazy var focusObserver = FocusObserver { [weak self] in self?.refresh() }
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    /// Called with every reason not to count focus now, when one comes or goes.
    var onSuspensionsChange: ((Set<String>) -> Void)?
    private var suspensions: Set<String> = [] {
        didSet { onSuspensionsChange?(suspensions) }
    }
    private var isIdle = false

    init(registry: WindowRegistry, history: FocusHistory) {
        self.registry = registry
        self.history = history
    }

    // MARK: - Lifecycle

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { tracker, _ in tracker.refresh() }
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
            observe(center, begin) { tracker, _ in tracker.suspend(reason) }
            observe(center, end) { tracker, _ in tracker.resume(reason) }
        }

        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)

        refresh()
    }

    // MARK: - Queries

    /// Focus per window since launch, including the period in progress.
    func focusSummary(now: Date = .now) -> [UUID: WindowFocus] {
        var all = history.intervals
        if var current = open?.period {
            current.end = now
            all.append(current)
        }
        return FocusStats.summarize(all)
    }

    /// Deletes every focus period; the one in progress starts over now.
    func deleteAllHistory() async {
        windowsInFocus = open.map { [$0.period.windowID] } ?? []
        open?.period.start = .now
        await history.deleteAll()
    }

    // MARK: - Focus detection

    func refresh(now: Date = .now) {
        guard suspensions.isEmpty, !isIdle else { return }
        let target = currentTarget(now: now)
        if let open, let target, open.period.windowID == target.period.windowID {
            // Same window, maybe a new title (another tab, a page loading, a counter): the period goes on.
            // Ending it here would drop the focus time of windows whose title changes more than once a second,
            // since periods under `minimumDuration` aren't recorded.
            return
        }
        closeOpen(at: now)
        if let target {
            open = target
            noteFocus(on: target)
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

    private func currentTarget(now: Date) -> Focus? {
        guard AXIsProcessTrusted(),
              let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              // Excluded apps aren't observed or read at all, not just left out of the log.
              !shouldIgnore(app.bundleIdentifier)
        else {
            focusObserver.stop()
            return nil
        }
        let pid = app.processIdentifier
        let window = AX.focusedWindow(ofAppWithPID: pid)
        focusObserver.watch(pid: pid, window: window)

        guard let window else { return nil }
        // Windows hidden from their card, or private, aren't recorded.
        let windowID = registry.id(for: window, pid: pid)
        guard !registry.isHidden(windowID), privateWindows?.isPrivate(windowID, pid: pid) != true else { return nil }

        return (window, FocusInterval(windowID: windowID, app: app, start: now))
    }

    /// `target` is now the window in focus on its desktop. Accessibility lists only the windows of the desktop
    /// on screen (on every display), so the windows in focus it lists on the same display share its desktop;
    /// the others are on desktops you've left, and stay in focus there.
    private func noteFocus(on target: Focus) {
        var listed: [pid_t: [AXUIElement]] = [:]
        func isListed(_ element: AXUIElement, pid: pid_t) -> Bool {
            let windows = listed[pid] ?? AX.standardWindows(ofAppWithPID: pid)
            listed[pid] = windows
            return windows.contains { CFEqual($0, element) }
        }
        // Right after a switch of desktop, Accessibility may still list the old one. Until it lists this window,
        // it can't tell which windows share its desktop, so the others stay as they are.
        guard isListed(target.element, pid: target.period.pid) else {
            windowsInFocus.insert(target.period.windowID)
            return
        }
        let display = AX.display(of: target.element)
        windowsInFocus = WindowsInFocus.focus(target.period.windowID, in: windowsInFocus) { id in
            guard let entry = registry.entry(for: id), AX.isAlive(entry.element) else { return true } // closed
            guard isListed(entry.element, pid: entry.pid) else { return false }
            let other = AX.display(of: entry.element)
            return display == nil || other == nil || display == other
        }
    }

    private func closeOpen(at end: Date) {
        guard var period = open?.period else { return }
        open = nil
        period.end = max(end, period.start)
        // An app excluded or a window hidden since the period began isn't recorded.
        guard period.duration >= Self.minimumDuration,
              !shouldIgnore(period.bundleID), !registry.isHidden(period.windowID),
              privateWindows?.isPrivate(period.windowID, pid: period.pid) != true else { return }
        history.record(period)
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
        if open?.period.pid == pid { closeOpen(at: .now) }
        focusObserver.stop(pid: pid)
        registry.forget(pid: pid)
    }

    // MARK: - Notifications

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
