import AppKit
import Observation

/// Keeps what Settings and onboarding show current (permissions, login item, history) while either window is
/// visible, and stops as soon as both are closed. One timer for everything; nothing runs in the background.
@MainActor
@Observable
final class LiveRefresh {
    static let shared = LiveRefresh()
    static let interval: TimeInterval = 1

    /// Advances on every refresh. Views that show live state refresh when it changes.
    private(set) var tick = 0

    @ObservationIgnored private var visibleWindows: Set<ObjectIdentifier> = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var closeObservers: [ObjectIdentifier: NSObjectProtocol] = [:]
    @ObservationIgnored private var activeObserver: NSObjectProtocol?
    /// What to refresh on each tick besides the views' own state.
    @ObservationIgnored var onTick: () -> Void = { PermissionStatus.shared.refresh() }

    var isRunning: Bool { timer != nil }

    /// `window` is on screen: refresh now, then every second until it (and any other) closes.
    func windowShown(_ window: NSWindow) {
        let id = ObjectIdentifier(window)
        visibleWindows.insert(id)
        if closeObservers[id] == nil {
            closeObservers[id] = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowClosed(id) }
            }
        }
        refresh()
        start()
    }

    private func windowClosed(_ id: ObjectIdentifier) {
        visibleWindows.remove(id)
        if visibleWindows.isEmpty { stop() }
    }

    private func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // Coming back from System Settings: refresh at once rather than on the next tick.
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        Log.app.notice("live refresh started")
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        if let activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
        activeObserver = nil
        Log.app.notice("live refresh stopped")
    }

    private func refresh() {
        onTick()
        tick &+= 1
    }
}
