import Foundation
import Testing
@testable import Amainar

struct FocusStatsTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    let a = UUID()
    let b = UUID()

    func interval(_ id: UUID, from start: TimeInterval, to end: TimeInterval) -> FocusInterval {
        FocusInterval(windowID: id, bundleID: "com.example", appName: "Example", pid: 1, title: "T",
                      document: nil, start: t0 + start, end: t0 + end)
    }

    @Test func summarizesTotalsAndFirstAndLastFocusPerWindow() {
        let summary = FocusStats.summarize([
            interval(a, from: 0, to: 30),
            interval(b, from: 30, to: 40),
            interval(a, from: 40, to: 100),
        ])
        #expect(summary[a] == WindowFocus(total: 90, lastFocus: t0 + 100, firstFocus: t0))
        #expect(summary[b] == WindowFocus(total: 10, lastFocus: t0 + 40, firstFocus: t0 + 30))
    }

    @Test func firstFocusIsTheEarliestStartInAnyOrder() {
        let summary = FocusStats.summarize([interval(a, from: 40, to: 100), interval(a, from: 5, to: 30)])
        #expect(summary[a]?.firstFocus == t0 + 5)
        #expect(summary[a]?.lastFocus == t0 + 100)
    }

    @Test func emptyInputGivesEmptySummary() {
        #expect(FocusStats.summarize([]).isEmpty)
    }

    @Test func negativeIntervalsCountAsZero() {
        let summary = FocusStats.summarize([interval(a, from: 50, to: 10)])
        #expect(summary[a]?.total == 0)
    }
}
