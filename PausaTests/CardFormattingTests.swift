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

    @Test func focusSummaryLine() {
        let focus = WindowFocus(total: 12 * 60, lastFocus: now - 180)
        #expect(CardFormatting.focusSummary(focus) == "12 min of focus")
        #expect(CardFormatting.focusSummary(nil) == "Not focused since Pausa started")
    }

    @Test func emptyTitleSaysUntitled() {
        #expect(CardFormatting.title("  ") == "Untitled window")
        #expect(CardFormatting.title("Budget") == "Budget")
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

    @Test func listNameNamesTheAppAndFitsOnOneLine() {
        #expect(CardFormatting.listName("Inbox", appName: "Google Chrome") == "Google Chrome — Inbox")
        #expect(CardFormatting.listName("  ", appName: "Notes") == "Notes — Untitled window")
        let long = String(repeating: "a", count: 80)
        let name = CardFormatting.listName(long, appName: "Safari", maxTitleLength: 60)
        #expect(name == "Safari — " + String(repeating: "a", count: 59) + "…")
    }
}
