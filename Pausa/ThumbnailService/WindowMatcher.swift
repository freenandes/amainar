import CoreGraphics
import Foundation

/// Matches AX windows to ScreenCaptureKit windows by pid + frame + title + on-screen state.
/// Pure logic; no private APIs (`_AXUIElementGetWindow`) involved.
enum WindowMatcher {
    struct Window: Sendable {
        let id: UUID
        let pid: Int32
        let title: String
        let frame: CGRect
        /// False for minimised windows, hidden apps and other desktops; nil when unknown.
        var expectedOnScreen: Bool? = nil
    }

    struct Candidate: Sendable {
        let windowID: CGWindowID
        let pid: Int32
        let title: String
        let frame: CGRect
        var isOnScreen: Bool = true
    }

    struct Result: Equatable {
        /// Visible windows → their screen-capture window.
        var matches: [UUID: CGWindowID] = [:]
        /// Every screen-capture window paired with something, hidden windows included.
        var claimed: Set<CGWindowID> = []
    }

    /// Frames further apart than this (sum of origin and size deltas, in points) never match.
    static let maxFrameDistance: CGFloat = 40
    static let differentTitlePenalty: CGFloat = 20

    static func titlePenalty(_ a: String, _ b: String) -> CGFloat {
        let a = a.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = b.trimmingCharacters(in: .whitespacesAndNewlines)
        if a == b { return 0 }
        if a.isEmpty || b.isEmpty { return 10 }
        if a.localizedCaseInsensitiveContains(b) || b.localizedCaseInsensitiveContains(a) { return 4 }
        return differentTitlePenalty
    }

    /// One-to-one assignment, best scores first.
    ///
    /// `hidden` windows (private browser windows) never get a match in `matches`, but they take part
    /// so a visible window can't be paired with their screen-capture window. They win ties.
    static func match(_ windows: [Window], hidden: [Window] = [], to candidates: [Candidate]) -> Result {
        var pairs: [(score: CGFloat, tieBreak: Int, window: UUID, isHidden: Bool, candidate: CGWindowID)] = []
        for (list, isHidden) in [(windows, false), (hidden, true)] {
            for window in list {
                for candidate in candidates where candidate.pid == window.pid {
                    if let expected = window.expectedOnScreen, expected != candidate.isOnScreen { continue }
                    let distance = frameDistance(window.frame, candidate.frame)
                    guard distance <= maxFrameDistance else { continue }
                    let penalty = titlePenalty(window.title, candidate.title)
                    // Off-screen windows (other desktops) often share frames; only trust them with a similar title.
                    if !candidate.isOnScreen && penalty >= differentTitlePenalty { continue }
                    pairs.append((distance + penalty, isHidden ? 0 : 1, window.id, isHidden, candidate.windowID))
                }
            }
        }
        pairs.sort { ($0.score, $0.tieBreak) < ($1.score, $1.tieBreak) }

        var result = Result()
        var pairedWindows = Set<UUID>()
        for pair in pairs where !pairedWindows.contains(pair.window) && !result.claimed.contains(pair.candidate) {
            pairedWindows.insert(pair.window)
            result.claimed.insert(pair.candidate)
            if !pair.isHidden { result.matches[pair.window] = pair.candidate }
        }
        return result
    }

    static func frameDistance(_ a: CGRect, _ b: CGRect) -> CGFloat {
        abs(a.minX - b.minX) + abs(a.minY - b.minY) + abs(a.width - b.width) + abs(a.height - b.height)
    }
}
