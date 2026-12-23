import ApplicationServices
import CoreGraphics
import Foundation

/// Gives each window a stable ID for as long as it exists, without private APIs.
/// AX windows are identified by their AXUIElement (CFEqual), so IDs survive title changes and
/// stay valid while the window is on another desktop. Windows only ScreenCaptureKit can see
/// (desktops not visited since launch) are identified by their CGWindowID, and keep their ID once you visit.
///
/// It also holds the windows hidden from their card: not shown, captured or recorded for as long as they exist.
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

    private(set) var hiddenIDs: Set<UUID> = []
    /// Hidden while only ScreenCaptureKit could see them. When Accessibility first sees one of them (you visit
    /// its desktop), that AX window takes over its ID and the hidden state, before anything records or shows it.
    private(set) var hiddenScreenCaptureWindows: Set<CGWindowID> = []

    /// A window's frame and title, for matching it to a ScreenCaptureKit window. Replaced in tests.
    private let describe: (AXUIElement) -> (frame: CGRect, title: String)?
    /// Where the ScreenCaptureKit windows are now. Replaced in tests.
    private let screenCaptureCandidates: (Set<CGWindowID>) -> [WindowMatcher.Candidate]

    init(
        describe: @escaping (AXUIElement) -> (frame: CGRect, title: String)? = WindowRegistry.frameAndTitle,
        screenCaptureCandidates: @escaping (Set<CGWindowID>) -> [WindowMatcher.Candidate] = WindowRegistry.windowServerCandidates
    ) {
        self.describe = describe
        self.screenCaptureCandidates = screenCaptureCandidates
    }

    func id(for element: AXUIElement, pid: pid_t) -> UUID {
        let key = Key(element: element)
        if let id = ids[key] { return id }
        let windowID = screenCaptureWindow(for: element, pid: pid)
        let id = windowID.flatMap { screenCaptureIDs.removeValue(forKey: $0) } ?? UUID()
        ids[key] = id
        entriesByID[id] = Entry(id: id, element: element, pid: pid)
        if let windowID, hiddenScreenCaptureWindows.remove(windowID) != nil { hiddenIDs.insert(id) }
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

    func entry(for id: UUID) -> Entry? {
        entriesByID[id]
    }

    /// IDs of windows still known to exist (including ones on other desktops).
    var knownIDs: Set<UUID> { Set(entriesByID.keys).union(screenCaptureIDs.values) }

    // MARK: - Hidden windows

    func hide(_ id: UUID) {
        hiddenIDs.insert(id)
    }

    func hide(screenCaptureWindow windowID: CGWindowID) {
        hiddenScreenCaptureWindows.insert(windowID)
    }

    func unhide(_ id: UUID) {
        hiddenIDs.remove(id)
    }

    func unhide(screenCaptureWindow windowID: CGWindowID) {
        hiddenScreenCaptureWindows.remove(windowID)
    }

    /// Hides a window from its card: by AX element, or by `CGWindowID` while only ScreenCaptureKit sees it.
    func hide(_ window: CatalogWindow) {
        if window.element == nil, let windowID = window.screenCaptureWindowID {
            hide(screenCaptureWindow: windowID)
        } else {
            hide(window.id)
        }
    }

    func unhide(_ window: CatalogWindow) {
        if window.element == nil, let windowID = window.screenCaptureWindowID {
            unhide(screenCaptureWindow: windowID)
        } else {
            unhide(window.id)
        }
    }

    func isHidden(_ id: UUID) -> Bool {
        hiddenIDs.contains(id)
    }

    func isHidden(screenCaptureWindow windowID: CGWindowID) -> Bool {
        hiddenScreenCaptureWindows.contains(windowID)
    }

    func retainHiddenScreenCaptureWindows(_ existing: Set<CGWindowID>) {
        hiddenScreenCaptureWindows.formIntersection(existing)
    }

    // MARK: - Removal

    func forget(pid: pid_t) {
        let gone = entriesByID.values.filter { $0.pid == pid }
        for entry in gone { remove(entry) }
    }

    func pruneDeadWindows() {
        for entry in entriesByID.values where !AX.isAlive(entry.element) {
            remove(entry)
        }
    }

    private func remove(_ entry: Entry) {
        ids[Key(element: entry.element)] = nil
        entriesByID[entry.id] = nil
        hiddenIDs.remove(entry.id)
    }

    // MARK: - Matching

    /// Only an on-screen window counts: an AX window seen for the first time is one whose desktop you just
    /// switched to, so a window on another desktop with the same frame can't pass for it.
    private func screenCaptureWindow(for element: AXUIElement, pid: pid_t) -> CGWindowID? {
        let known = hiddenScreenCaptureWindows.union(screenCaptureIDs.keys)
        guard !known.isEmpty, let description = describe(element) else { return nil }
        let window = WindowMatcher.Window(id: UUID(), pid: pid, title: description.title, frame: description.frame, expectedOnScreen: true)
        let candidates = screenCaptureCandidates(known).filter { known.contains($0.windowID) }
        return WindowMatcher.match([window], to: candidates).matches[window.id]
    }

    nonisolated static func frameAndTitle(_ element: AXUIElement) -> (frame: CGRect, title: String)? {
        AX.frame(element).map { ($0, AX.string(element, kAXTitleAttribute) ?? "") }
    }

    /// Reads the windows' process, frame, title and on-screen state from the window server.
    nonisolated static func windowServerCandidates(_ windowIDs: Set<CGWindowID>) -> [WindowMatcher.Candidate] {
        let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.compactMap { window in
            guard let windowID = window[kCGWindowNumber as String] as? CGWindowID, windowIDs.contains(windowID),
                  let pid = window[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return nil }
            return WindowMatcher.Candidate(
                windowID: windowID, pid: pid, title: window[kCGWindowName as String] as? String ?? "",
                frame: frame, isOnScreen: window[kCGWindowIsOnscreen as String] as? Bool ?? false
            )
        }
    }
}
