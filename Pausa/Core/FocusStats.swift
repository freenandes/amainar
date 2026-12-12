import Foundation

/// Aggregated focus for one window.
struct WindowFocus: Equatable, Sendable {
    var total: TimeInterval
    var lastFocus: Date
}

/// Pure focus-time logic: totals, recency ordering, "barely started".
enum FocusStats {
    /// Windows with less focus than this are de-emphasised.
    static let barelyStartedThreshold: TimeInterval = 60

    static func summarize(_ intervals: [FocusInterval]) -> [UUID: WindowFocus] {
        var result: [UUID: WindowFocus] = [:]
        for interval in intervals {
            if var existing = result[interval.windowID] {
                existing.total += interval.duration
                existing.lastFocus = max(existing.lastFocus, interval.end)
                result[interval.windowID] = existing
            } else {
                result[interval.windowID] = WindowFocus(total: interval.duration, lastFocus: interval.end)
            }
        }
        return result
    }

    static func isBarelyStarted(_ focus: WindowFocus?) -> Bool {
        (focus?.total ?? 0) < barelyStartedThreshold
    }

    /// Most recently focused first; never-focused items last, ordered by `tieBreaker`.
    static func sortedByRecency<T>(
        _ items: [T],
        lastFocus: (T) -> Date?,
        tieBreaker: (T, T) -> Bool
    ) -> [T] {
        items.sorted { a, b in
            switch (lastFocus(a), lastFocus(b)) {
            case let (da?, db?) where da != db: return da > db
            case (.some, nil): return true
            case (nil, .some): return false
            default: return tieBreaker(a, b)
            }
        }
    }
}
