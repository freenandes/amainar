import AppKit
import SwiftUI
import Testing
@testable import Amainar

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
@Suite(.serialized)
struct SettingsWindowTests {
    private func withController(_ body: (SettingsWindowController, SettingsStore, NSWindow) async throws -> Void) async throws {
        let suite = "SettingsWindowTests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        let controller = SettingsWindowController(settings: settings, hasHistory: { true }, deleteHistory: {})
        controller.show()
        let window = try #require(controller.window)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(400))
        try await body(controller, settings, window)
    }

    @Test func fitsEachPaneInsideTheScreen() async throws {
        try await withController { controller, settings, window in
            let visible = try #require(window.screen?.visibleFrame)
            #expect(visible.contains(window.frame))
            #expect(window.title == "Amainar Settings")
            #expect(!window.styleMask.contains(.miniaturizable))
            #expect(!window.styleMask.contains(.resizable))
            #expect(window.toolbar?.selectedItemIdentifier?.rawValue == "general")
            // Shown for the test, but never on the user's screen or in front of their app.
            #expect(window.isVisible && window.alphaValue == 0 && !NSApp.isActive)
            Self.snapshot(window, "settings-general")
            let general = window.frame.height

            controller.show(pane: .privacy)
            #expect(settings.settingsPane == .privacy)
            try await Task.sleep(for: .milliseconds(600))
            #expect(window.title == "Amainar Settings")
            #expect(window.toolbar?.selectedItemIdentifier?.rawValue == "privacy")
            #expect(visible.contains(window.frame))
            // Privacy has more in it than General.
            #expect(window.frame.height > general + 100 || window.frame.height == visible.height)
            Self.snapshot(window, "settings-privacy")

            controller.show(pane: .about)
            try await Task.sleep(for: .milliseconds(600))
            #expect(window.toolbar?.selectedItemIdentifier?.rawValue == "about")
            #expect(visible.contains(window.frame))
            Self.snapshot(window, "settings-about")
        }
    }

    /// Renders the window into $TMPDIR/AmainarSnapshots, to look at the layout without running the app.
    static func snapshot(_ window: NSWindow, _ name: String) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let directory = FileManager.default.temporaryDirectory.appending(path: "AmainarSnapshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? rep.representation(using: .png, properties: [:])?.write(to: directory.appending(path: "\(name).png"))
    }
}

@MainActor
struct OnboardingWindowTests {
    @Test func fitsItsContent() async throws {
        let suite = "OnboardingWindowTests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = OnboardingWindowController(settings: SettingsStore(defaults: defaults))
        controller.show()
        try await Task.sleep(for: .milliseconds(400))
        let window = try #require(NSApp.windows.first { $0.title == "Welcome to Amainar" })
        defer { window.close() }
        #expect(window.titleVisibility == .hidden)
        #expect(!window.styleMask.contains(.miniaturizable))
        let visible = try #require(window.screen?.visibleFrame)
        #expect(window.frame.height < visible.height)
        #expect(window.frame.height > 400)
        SettingsWindowTests.snapshot(window, "onboarding")
    }
}

@MainActor
struct NeverRecordedListTests {
    /// Renders the list with a selected row, to check the selection is drawn (and its text readable).
    @Test func rendersASelectedRow() throws {
        let suite = "NeverRecordedListTests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        let first = try #require(settings.exclusions.bundleIDs.first { InstalledApp(bundleID: $0) != nil })
        let view = Form { Section("Never recorded") { NeverRecordedList(settings: settings, selection: first) } }
            .formStyle(.grouped)
            .frame(width: 440, height: 260)
        let window = TestWindows.make(.init(x: 0, y: 0, width: 440, height: 260))
        window.contentView = NSHostingView(rootView: view)
        defer { window.close() }
        window.layoutIfNeeded()
        SettingsWindowTests.snapshot(window, "never-recorded-selected")
    }
}
