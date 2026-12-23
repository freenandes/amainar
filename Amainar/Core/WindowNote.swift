import CryptoKit
import Foundation

/// A sentence you wrote on a window's card, and what finds that window again: its ID changes whenever its app or
/// Amainar restarts. The title and the file are kept as fingerprints, which can be compared but not read.
struct WindowNote: Codable, Equatable {
    static let maxLength = 200
    /// How long a note waits for its window to come back.
    static let patience: TimeInterval = 30 * 24 * 60 * 60

    var text: String
    let bundleID: String
    private var title: String?
    private var file: String?
    private var frame: CGRect
    /// It was its app's only window.
    private var isAlone: Bool
    private var lastSeen: Date

    // Only while Amainar runs: not written to disk.
    private(set) var windowID: UUID?
    private var pid: pid_t = 0
    /// Every window open along with the note's, so another of them can't be it.
    private var neighbors: Set<UUID> = []

    private enum CodingKeys: String, CodingKey {
        case text, bundleID, title, file, frame, isAlone, lastSeen
    }

    init(text: String, on window: CatalogWindow, among windows: [CatalogWindow], now: Date = .now) {
        self.text = text
        bundleID = window.bundleID
        (frame, isAlone, lastSeen) = (window.frame, false, now)
        see(window, among: windows, now: now)
    }

    /// What's kept of what you typed: nothing blank around it, and nil when that leaves nothing.
    static func finished(_ text: String?) -> String? {
        let text = String((text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
        return text.isEmpty ? nil : text
    }

    // MARK: - Finding the window again

    /// The notes, each with its window as it is now. One whose window is gone goes to the window that most surely
    /// is the same one, back after a restart, or waits.
    static func follow(_ notes: [WindowNote], to windows: [CatalogWindow], now: Date = .now) -> [WindowNote] {
        var notes = notes
        let byID = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var free = Set(byID.keys).subtracting(notes.compactMap(\.windowID))
        var lost = Set(notes.indices.filter { notes[$0].windowID.flatMap { byID[$0] } == nil })

        var pairs: [(note: Int, window: UUID, clue: Int, distance: CGFloat)] = []
        for index in lost {
            // Closed while its app kept running: where it was no longer says anything about the app's next windows.
            if windows.contains(where: { $0.pid == notes[index].pid }) { (notes[index].frame, notes[index].isAlone) = (.zero, false) }
            for window in windows where free.contains(window.id) {
                guard let match = notes[index].match(window, among: windows) else { continue }
                pairs.append((index, window.id, match.clue, match.distance))
            }
        }
        for pair in pairs.sorted(by: { ($0.clue, $0.distance) < ($1.clue, $1.distance) })
        where lost.contains(pair.note) && free.contains(pair.window) {
            lost.remove(pair.note)
            free.remove(pair.window)
            notes[pair.note].windowID = pair.window
        }
        for index in notes.indices {
            if let window = notes[index].windowID.flatMap({ byID[$0] }) { notes[index].see(window, among: windows, now: now) }
        }
        return notes.filter { now.timeIntervalSince($0.lastSeen) < patience }
    }

    private mutating func see(_ window: CatalogWindow, among windows: [CatalogWindow], now: Date) {
        title = Self.title(of: window)
        file = Self.file(of: window) ?? file // ScreenCaptureKit doesn't know it
        frame = window.frame
        isAlone = Self.isAlone(window, among: windows)
        lastSeen = now
        windowID = window.id
        pid = window.pid
        neighbors = Set(windows.map(\.id))
    }

    /// How sure it is that this is the note's window, 0 the surest; nil if it isn't. Ties go to the closest frame.
    private func match(_ window: CatalogWindow, among windows: [CatalogWindow]) -> (clue: Int, distance: CGFloat)? {
        guard window.bundleID == bundleID, !neighbors.contains(window.id) else { return nil }
        let distance = WindowMatcher.frameDistance(frame, window.frame)
        let otherFile = Self.file(of: window)
        if let file, file == otherFile { return (0, distance) }
        if let title, title == Self.title(of: window) { return (1, distance) }
        if distance <= WindowMatcher.maxFrameDistance { return (2, distance) }
        guard isAlone, Self.isAlone(window, among: windows), file == nil || otherFile == nil else { return nil }
        return (3, distance)
    }

    private static func isAlone(_ window: CatalogWindow, among windows: [CatalogWindow]) -> Bool {
        !windows.contains { $0.id != window.id && $0.bundleID == window.bundleID }
    }

    // MARK: - Fingerprints

    /// Without what changes on its own, like the count in "Inbox (3)", and without the " - Google Chrome – Work"
    /// that Chromium browsers add for Accessibility but not for ScreenCaptureKit.
    private static func title(of window: CatalogWindow) -> String? {
        let page = window.title.components(separatedBy: " - \(window.appName.prefix { $0 != " " })")[0]
        return fingerprint(page.replacing(/\([\d.,]+\)/, with: "").lowercased().filter { $0.isLetter || $0.isNumber })
    }

    private static func file(of window: CatalogWindow) -> String? {
        guard let url = window.document.flatMap(URL.init(string:)), url.isFileURL else { return nil }
        return fingerprint(url.standardizedFileURL.path)
    }

    private static func fingerprint(_ text: String) -> String? {
        text.isEmpty ? nil : Data(SHA256.hash(data: Data(text.utf8))).base64EncodedString()
    }
}
