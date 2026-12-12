import AppKit
import Testing
@testable import Pausa

struct WindowFitTests {
    /// A 1440×900 screen with a 25 pt menu bar.
    private let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)

    @Test func tallContentIsCappedToTheScreen() {
        let frame = WindowFit.frame(for: CGRect(x: 400, y: 100, width: 520, height: 700), preferredHeight: 1600, minimumHeight: 300, within: visible)
        #expect(frame.height == 875)
        #expect(frame.minY >= visible.minY && frame.maxY <= visible.maxY)
    }

    @Test func shortContentKeepsItsHeightAndTopEdge() {
        let current = CGRect(x: 400, y: 300, width: 520, height: 400)
        let frame = WindowFit.frame(for: current, preferredHeight: 500, minimumHeight: 300, within: visible)
        #expect(frame.height == 500)
        #expect(frame.maxY == current.maxY)
    }

    @Test func windowHangingOffTheBottomMovesUp() {
        let frame = WindowFit.frame(for: CGRect(x: 400, y: -200, width: 520, height: 600), preferredHeight: 600, minimumHeight: 300, within: visible)
        #expect(frame.minY == visible.minY)
        #expect(frame.height == 600)
    }

    @Test func minimumNeverBeatsTheScreen() {
        let tiny = CGRect(x: 0, y: 0, width: 800, height: 240)
        let frame = WindowFit.frame(for: CGRect(x: 0, y: 0, width: 520, height: 600), preferredHeight: 600, minimumHeight: 300, within: tiny)
        #expect(frame.height == 240)
    }

    @Test func screenOffsetsAreRespected() {
        // A second display to the right, with its usable area starting higher up.
        let second = CGRect(x: 1440, y: 80, width: 1280, height: 720)
        let frame = WindowFit.frame(for: CGRect(x: 100, y: 0, width: 520, height: 900), preferredHeight: 900, minimumHeight: 300, within: second)
        #expect(second.contains(frame))
    }
}

@MainActor
struct SettingsWindowTests {
    @Test func opensInsideTheScreenAndScrollsWhenShort() async throws {
        let defaults = try #require(UserDefaults(suiteName: "SettingsWindowTests"))
        defer { defaults.removePersistentDomain(forName: "SettingsWindowTests") }
        let controller = SettingsWindowController(settings: SettingsStore(defaults: defaults), deleteHistory: {})
        controller.show()
        let window = try #require(controller.window)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))

        let visible = try #require(window.screen?.visibleFrame)
        #expect(window.frame.height <= visible.height)
        #expect(visible.contains(window.frame))
        // Opens as tall as the content needs (here, more than the minimum), capped by the screen.
        #expect(window.contentRect(forFrameRect: window.frame).height > SettingsWindowController.minimumContentHeight + 100)

        // Shorter than its content: the form scrolls.
        window.setContentSize(NSSize(width: SettingsWindowController.contentWidth, height: SettingsWindowController.minimumContentHeight))
        try await Task.sleep(for: .milliseconds(300))
        let scrollView = try #require(Self.scrollViews(in: window.contentView).max { $0.frame.height < $1.frame.height })
        let documentHeight = scrollView.documentView?.frame.height ?? 0
        #expect(documentHeight > scrollView.contentView.bounds.height)
    }

    private static func scrollViews(in view: NSView?) -> [NSScrollView] {
        guard let view else { return [] }
        return (view as? NSScrollView).map { [$0] } ?? [] + view.subviews.flatMap { scrollViews(in: $0) }
    }
}
