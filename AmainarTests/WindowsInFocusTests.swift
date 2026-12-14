import Foundation
import Testing
@testable import Amainar

struct WindowsInFocusTests {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    @Test func aWindowTakesThePlaceOfTheOneOnItsDesktop() {
        // a was in focus on this desktop, c on another one.
        let result = WindowsInFocus.focus(b, in: [a, c], sharesDesktop: { $0 == a })
        #expect(result == [b, c])
    }

    @Test func oneWindowPerDesktopYouVisited() {
        let desktopOf = [a: 1, b: 1, c: 2, d: 3]
        var inFocus: Set<UUID> = []
        for window in [a, c, b, d, c] {
            inFocus = WindowsInFocus.focus(window, in: inFocus, sharesDesktop: { desktopOf[$0] == desktopOf[window] })
        }
        #expect(inFocus == [b, c, d])
    }

    @Test func focusingTheSameWindowAgainChangesNothing() {
        let result = WindowsInFocus.focus(a, in: [a, c], sharesDesktop: { _ in true })
        #expect(result == [a])
        #expect(WindowsInFocus.focus(c, in: [a, c], sharesDesktop: { _ in false }) == [a, c])
    }
}
