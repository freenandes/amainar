import Foundation
import Testing
@testable import Amainar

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
        let focus = WindowFocus(total: 12 * 60, lastFocus: now - 180, firstFocus: now - 3600)
        #expect(CardFormatting.focusSummary(focus) == "12 min of focus")
        #expect(CardFormatting.focusSummary(nil) == "Not focused since Amainar started")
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

    @Test func placeMarksTheWindowsOnThisDesktop() {
        #expect(CardFormatting.place(isMinimized: false, isOnOtherDesktop: false) == "On this desktop")
        #expect(CardFormatting.place(isMinimized: false, isOnOtherDesktop: true) == nil)
        #expect(CardFormatting.place(isMinimized: true, isOnOtherDesktop: false) == "Minimized")
    }

    @Test func thumbnailAspectRatioFollowsTheWindowNoTallerThanSquare() {
        #expect(CardFormatting.thumbnailAspectRatio(CGSize(width: 1600, height: 1000)) == 1.6)
        #expect(CardFormatting.thumbnailAspectRatio(CGSize(width: 400, height: 900)) == 1)
        #expect(CardFormatting.thumbnailAspectRatio(.zero) == 1.6)
    }

    @Test func menuTitleNamesTheAppOnOneLine() {
        #expect(CardFormatting.menuTitle("Inbox", appName: "Google Chrome") == "Google Chrome — Inbox")
        #expect(CardFormatting.menuTitle("Claude", appName: "Claude") == "Claude")
        #expect(CardFormatting.menuTitle("Untitled window", appName: "Notes") == "Notes — Untitled window")
        #expect(CardFormatting.menuTitle("Two\nlines", appName: "Mail") == "Mail — Two lines")
        let long = String(repeating: "a", count: 80)
        #expect(CardFormatting.menuTitle(long, appName: "Safari", maxLength: 60) == "Safari — " + String(repeating: "a", count: 59) + "…")
        #expect(CardFormatting.menuTitle(String(repeating: "a", count: 60), appName: "Safari", maxLength: 60) == "Safari — " + String(repeating: "a", count: 60))
    }
}
