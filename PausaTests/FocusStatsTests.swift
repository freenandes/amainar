import Foundation
import Testing
@testable import Pausa

struct FocusStatsTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    let a = UUID()
    let b = UUID()

    func interval(_ id: UUID, from start: TimeInterval, to end: TimeInterval) -> FocusInterval {
        FocusInterval(windowID: id, bundleID: "com.example", appName: "Example", pid: 1, title: "T",
                      document: nil, start: t0 + start, end: t0 + end)
    }

    @Test func summarizesTotalsAndLastFocusPerWindow() {
        let summary = FocusStats.summarize([
            interval(a, from: 0, to: 30),
            interval(b, from: 30, to: 40),
            interval(a, from: 40, to: 100),
        ])
        #expect(summary[a] == WindowFocus(total: 90, lastFocus: t0 + 100))
        #expect(summary[b] == WindowFocus(total: 10, lastFocus: t0 + 40))
    }

    @Test func emptyInputGivesEmptySummary() {
        #expect(FocusStats.summarize([]).isEmpty)
    }

    @Test func negativeIntervalsCountAsZero() {
        let summary = FocusStats.summarize([interval(a, from: 50, to: 10)])
        #expect(summary[a]?.total == 0)
    }

    @Test func barelyStartedBelowOneMinute() {
        #expect(FocusStats.isBarelyStarted(nil))
        #expect(FocusStats.isBarelyStarted(WindowFocus(total: 59.9, lastFocus: t0)))
        #expect(!FocusStats.isBarelyStarted(WindowFocus(total: 60, lastFocus: t0)))
    }

    @Test func sortsMostRecentFirstAndNeverFocusedLast() {
        struct Item { let name: String; let last: Date? }
        let items = [
            Item(name: "never-b", last: nil),
            Item(name: "old", last: t0),
            Item(name: "never-a", last: nil),
            Item(name: "recent", last: t0 + 500),
        ]
        let sorted = FocusStats.sortedByRecency(items, lastFocus: \.last, tieBreaker: { $0.name < $1.name })
        #expect(sorted.map(\.name) == ["recent", "old", "never-a", "never-b"])
    }

    @Test func equalRecencyUsesTieBreaker() {
        let items = [("b", t0), ("a", t0)]
        let sorted = FocusStats.sortedByRecency(items, lastFocus: { $0.1 }, tieBreaker: { $0.0 < $1.0 })
        #expect(sorted.map(\.0) == ["a", "b"])
    }
}
