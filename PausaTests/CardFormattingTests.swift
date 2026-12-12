import Foundation
import Testing
@testable import Pausa

struct CardFormattingTests {
    let now = Date(timeIntervalSince1970: 2_000_000)

    @Test(arguments: [
        (0.0, "0 s"), (45.9, "45 s"), (60, "1 min"), (59 * 60 + 59, "59 min"),
        (3600, "1 h"), (3600 + 5 * 60, "1 h 5 min"), (-10, "0 s"),
    ] as [(TimeInterval, String)])
    func focusDuration(seconds: TimeInterval, expected: String) {
        #expect(CardFormatting.focusDuration(seconds) == expected)
    }

    @Test(arguments: [
        (10.0, "just now"), (60, "1 min ago"), (59 * 60, "59 min ago"),
        (2 * 3600, "2 h ago"), (3 * 86400, "3 d ago"), (-30, "just now"),
    ] as [(TimeInterval, String)])
    func relativeTime(secondsAgo: TimeInterval, expected: String) {
        #expect(CardFormatting.relativeTime(since: now - secondsAgo, now: now) == expected)
    }

    @Test func focusSummaryLine() {
        let focus = WindowFocus(total: 12 * 60, lastFocus: now - 180)
        #expect(CardFormatting.focusSummary(focus, now: now) == "12 min of focus · 3 min ago")
        #expect(CardFormatting.focusSummary(nil, now: now) == "Not focused since Pausa started")
    }

    @Test func emptyTitleFallsBackToAppName() {
        #expect(CardFormatting.title("  ", appName: "Notes") == "Untitled Notes window")
        #expect(CardFormatting.title("Budget", appName: "Numbers") == "Budget")
    }

    @Test func documentNameFromFileURL() {
        let doc = "file:///Users/me/Documents/Q3%20Pricing.key"
        #expect(CardFormatting.documentName(doc, title: "Keynote") == "Q3 Pricing.key")
    }

    @Test func documentNameHiddenWhenTitleAlreadyShowsIt() {
        let doc = "file:///Users/me/Documents/Q3%20Pricing.key"
        #expect(CardFormatting.documentName(doc, title: "Q3 Pricing") == nil)
        #expect(CardFormatting.documentName(doc, title: "Q3 Pricing.key — Edited") == nil)
    }

    @Test func documentNameMissing() {
        #expect(CardFormatting.documentName(nil, title: "x") == nil)
        #expect(CardFormatting.documentName("", title: "x") == nil)
    }
}
