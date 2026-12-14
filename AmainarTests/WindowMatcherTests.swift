import CoreGraphics
import Foundation
import Testing
@testable import Amainar

struct WindowMatcherTests {
    let frame = CGRect(x: 100, y: 100, width: 800, height: 600)

    @Test func matchesSamePidAndFrame() {
        let w = WindowMatcher.Window(id: UUID(), pid: 10, title: "Doc", frame: frame)
        let result = WindowMatcher.match([w], to: [
            .init(windowID: 1, pid: 11, title: "Doc", frame: frame),
            .init(windowID: 2, pid: 10, title: "Doc", frame: frame),
        ])
        #expect(result.matches[w.id] == 2)
    }

    @Test func toleratesSmallFrameDifferences() {
        let w = WindowMatcher.Window(id: UUID(), pid: 10, title: "", frame: frame)
        let result = WindowMatcher.match([w], to: [
            .init(windowID: 7, pid: 10, title: "", frame: frame.offsetBy(dx: 2, dy: -3)),
        ])
        #expect(result.matches[w.id] == 7)
    }

    @Test func rejectsFarFrames() {
        let w = WindowMatcher.Window(id: UUID(), pid: 10, title: "Doc", frame: frame)
        let result = WindowMatcher.match([w], to: [
            .init(windowID: 1, pid: 10, title: "Doc", frame: frame.offsetBy(dx: 300, dy: 0)),
        ])
        #expect(result.matches.isEmpty)
    }

    @Test func titleDisambiguatesIdenticalFrames() {
        let a = WindowMatcher.Window(id: UUID(), pid: 10, title: "Alpha", frame: frame)
        let b = WindowMatcher.Window(id: UUID(), pid: 10, title: "Beta", frame: frame)
        let result = WindowMatcher.match([a, b], to: [
            .init(windowID: 1, pid: 10, title: "Beta", frame: frame),
            .init(windowID: 2, pid: 10, title: "Alpha", frame: frame),
        ])
        #expect(result.matches[a.id] == 2)
        #expect(result.matches[b.id] == 1)
    }

    @Test func assignmentIsOneToOne() {
        let a = WindowMatcher.Window(id: UUID(), pid: 10, title: "X", frame: frame)
        let b = WindowMatcher.Window(id: UUID(), pid: 10, title: "X", frame: frame)
        let result = WindowMatcher.match([a, b], to: [.init(windowID: 1, pid: 10, title: "X", frame: frame)])
        #expect(result.matches.count == 1)
    }

    // The Chrome bug: a normal window must never get the private window's picture.

    @Test func hiddenWindowClaimsItsOwnCaptureWindow() {
        let normal = WindowMatcher.Window(id: UUID(), pid: 10, title: "Docs", frame: frame)
        let incognito = WindowMatcher.Window(id: UUID(), pid: 10, title: "New Tab - Incognito", frame: frame)
        // Window-server titles don't match AX titles exactly.
        let result = WindowMatcher.match([normal], hidden: [incognito], to: [
            .init(windowID: 1, pid: 10, title: "New Tab", frame: frame),
            .init(windowID: 2, pid: 10, title: "Docs", frame: frame),
        ])
        #expect(result.matches[normal.id] == 2)
        #expect(result.matches[incognito.id] == nil)
        #expect(result.claimed == [1, 2])
    }

    @Test func hiddenWindowWinsTies() {
        let normal = WindowMatcher.Window(id: UUID(), pid: 10, title: "A", frame: frame)
        let incognito = WindowMatcher.Window(id: UUID(), pid: 10, title: "B", frame: frame)
        let result = WindowMatcher.match([normal], hidden: [incognito], to: [
            .init(windowID: 1, pid: 10, title: "C", frame: frame),
        ])
        #expect(result.matches.isEmpty)
        #expect(result.claimed == [1])
    }

    @Test func onScreenWindowNeverMatchesOffScreenCapture() {
        // A private window on another desktop, same frame (both maximized).
        let normal = WindowMatcher.Window(id: UUID(), pid: 10, title: "Docs", frame: frame, expectedOnScreen: true)
        let result = WindowMatcher.match([normal], to: [
            .init(windowID: 1, pid: 10, title: "Docs", frame: frame, isOnScreen: false),
        ])
        #expect(result.matches.isEmpty)
    }

    @Test func offScreenMatchesNeedSimilarTitles() {
        let other = WindowMatcher.Window(id: UUID(), pid: 10, title: "Report", frame: frame, expectedOnScreen: false)
        let different = WindowMatcher.match([other], to: [
            .init(windowID: 1, pid: 10, title: "Secret", frame: frame, isOnScreen: false),
        ])
        #expect(different.matches.isEmpty)

        let similar = WindowMatcher.match([other], to: [
            .init(windowID: 1, pid: 10, title: "Report — Edited", frame: frame, isOnScreen: false),
        ])
        #expect(similar.matches[other.id] == 1)
    }

    @Test func titlePenalties() {
        #expect(WindowMatcher.titlePenalty("Docs", "Docs") == 0)
        #expect(WindowMatcher.titlePenalty("Docs - Google Chrome", "docs") < WindowMatcher.titlePenalty("", "Docs"))
        #expect(WindowMatcher.titlePenalty("", "Docs") < WindowMatcher.titlePenalty("Docs", "Mail"))
    }
}
