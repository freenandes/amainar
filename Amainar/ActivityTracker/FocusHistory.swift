import Foundation

/// The focus periods recorded since launch, in memory for the view, and the focus log on disk.
/// Every change goes to both.
@MainActor
final class FocusHistory {
    private(set) var intervals: [FocusInterval] = []
    private let store: FocusLogStore

    init(store: FocusLogStore) {
        self.store = store
    }

    func record(_ interval: FocusInterval) {
        intervals.append(interval)
        let store = self.store
        Task.detached(priority: .utility) {
            do { try await store.append(interval) } catch { Log.tracker.error("could not write the focus log: \(error.localizedDescription, privacy: .private)") }
        }
    }

    /// Drops an app's history (after it gets excluded).
    func forget(bundleID: String) async {
        let id = bundleID.lowercased()
        intervals.removeAll { $0.bundleID.lowercased() == id }
        await updateLog("remove an app's history") { try await $0.removeEntries(bundleID: bundleID) }
    }

    /// Drops a window's history (after it gets hidden from its card).
    func forget(windowID: UUID) async {
        intervals.removeAll { $0.windowID == windowID }
        await updateLog("remove a window's history") { try await $0.removeEntries(windowID: windowID) }
    }

    /// Drops the history that ended before `date` (the retention period).
    func forget(endedBefore date: Date) async {
        intervals.removeAll { $0.end < date }
        await updateLog("remove old history") { try await $0.removeEntries(endedBefore: date) }
    }

    /// Logs written before Amainar 0.1 also kept window titles, file paths, app names and process IDs: they're
    /// rewritten once without them.
    func removeOldFields(defaults: UserDefaults = .standard) async {
        let key = "focusLogKeepsOnlyFocusTime"
        guard !defaults.bool(forKey: key) else { return }
        do {
            try await store.rewrite()
            defaults.set(true, forKey: key)
        } catch {
            Log.tracker.error("could not rewrite the focus log: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// Whether any focus period has been recorded (and kept).
    func hasEntries() async -> Bool {
        if !intervals.isEmpty { return true }
        return (try? await store.hasEntries()) ?? false
    }

    func deleteAll() async {
        intervals.removeAll()
        await updateLog("delete the focus log") { try await $0.deleteAll() }
    }

    private func updateLog(_ action: String, _ change: (FocusLogStore) async throws -> Void) async {
        do {
            try await change(store)
        } catch {
            Log.tracker.error("could not \(action, privacy: .public): \(error.localizedDescription, privacy: .private)")
        }
    }
}
