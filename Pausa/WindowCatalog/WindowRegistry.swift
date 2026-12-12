import ApplicationServices
import CoreGraphics
import Foundation

/// Gives each window a stable ID for as long as it exists, without private APIs.
/// AX windows are identified by their AXUIElement (CFEqual), so IDs survive title changes and
/// stay valid while the window is on another desktop. Windows only ScreenCaptureKit can see
/// (desktops not visited since launch) are identified by their CGWindowID.
@MainActor
final class WindowRegistry {
    struct Entry {
        let id: UUID
        let element: AXUIElement
        let pid: pid_t
    }

    private struct Key: Hashable {
        let element: AXUIElement
        static func == (lhs: Key, rhs: Key) -> Bool { CFEqual(lhs.element, rhs.element) }
        func hash(into hasher: inout Hasher) { hasher.combine(CFHash(element)) }
    }

    private var ids: [Key: UUID] = [:]
    private var entriesByID: [UUID: Entry] = [:]
    private var screenCaptureIDs: [CGWindowID: UUID] = [:]

    func id(for element: AXUIElement, pid: pid_t) -> UUID {
        let key = Key(element: element)
        if let id = ids[key] { return id }
        let id = UUID()
        ids[key] = id
        entriesByID[id] = Entry(id: id, element: element, pid: pid)
        return id
    }

    func id(forScreenCaptureWindow windowID: CGWindowID) -> UUID {
        if let id = screenCaptureIDs[windowID] { return id }
        let id = UUID()
        screenCaptureIDs[windowID] = id
        return id
    }

    /// Keeps IDs only for the screen-capture-only windows still around.
    func retainScreenCaptureWindows(_ windowIDs: Set<CGWindowID>) {
        screenCaptureIDs = screenCaptureIDs.filter { windowIDs.contains($0.key) }
    }

    var entries: [Entry] { Array(entriesByID.values) }

    /// IDs of windows still known to exist (including ones on other desktops).
    var knownIDs: Set<UUID> { Set(entriesByID.keys).union(screenCaptureIDs.values) }

    func forget(pid: pid_t) {
        let gone = entriesByID.values.filter { $0.pid == pid }
        for entry in gone { remove(entry) }
    }

    /// Drops windows that no longer exist (closed).
    func pruneDeadWindows() {
        for entry in entriesByID.values where !AX.isAlive(entry.element) {
            remove(entry)
        }
    }

    func removeAll() {
        ids.removeAll()
        entriesByID.removeAll()
        screenCaptureIDs.removeAll()
    }

    private func remove(_ entry: Entry) {
        ids[Key(element: entry.element)] = nil
        entriesByID[entry.id] = nil
    }
}
