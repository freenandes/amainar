import Foundation

/// Aggregated focus for one window.
struct WindowFocus: Equatable, Sendable {
    var total: TimeInterval
    /// When you were last in the window.
    var lastFocus: Date
    /// When Amainar first recorded you in it: as close as Amainar gets to when the window was opened.
    var firstFocus: Date
}

/// Pure focus-time logic. Ordering lives in `WindowOrder`.
enum FocusStats {
    static func summarize(_ intervals: [FocusInterval]) -> [UUID: WindowFocus] {
        var result: [UUID: WindowFocus] = [:]
        for interval in intervals {
            if var existing = result[interval.windowID] {
                existing.total += interval.duration
                existing.lastFocus = max(existing.lastFocus, interval.end)
                existing.firstFocus = min(existing.firstFocus, interval.start)
                result[interval.windowID] = existing
            } else {
                result[interval.windowID] = WindowFocus(
                    total: interval.duration, lastFocus: interval.end, firstFocus: interval.start
                )
            }
        }
        return result
    }
}
