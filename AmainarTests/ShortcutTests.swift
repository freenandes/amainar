import AppKit
import KeyboardShortcuts
import Testing
@testable import Amainar

struct ShortcutRulesTests {
    private let p = 35, k = 40, c = 8, escape = 53, delete = 51, f5 = 96, space = 49

    @Test func acceptsTwoOrMoreOfCommandControlOption() {
        #expect(ShortcutRules.evaluate(keyCode: p, modifiers: [.control, .option, .command]) == .accept(.amainarDefault))
        #expect(ShortcutRules.evaluate(keyCode: k, modifiers: [.command, .option, .shift]) == .accept(.init(.k, modifiers: [.command, .option, .shift])))
        #expect(ShortcutRules.evaluate(keyCode: p, modifiers: [.option, .command]) == .accept(.init(.p, modifiers: [.option, .command])))
    }

    @Test func ignoresCapsLockAndFn() {
        #expect(ShortcutRules.evaluate(keyCode: p, modifiers: [.control, .option, .command, .capsLock, .function]) == .accept(.amainarDefault))
    }

    @Test func escapeCancelsUnlessItHasModifiers() {
        #expect(ShortcutRules.evaluate(keyCode: escape, modifiers: []) == .cancel)
        #expect(ShortcutRules.evaluate(keyCode: escape, modifiers: [.control, .option]) == .accept(.init(.escape, modifiers: [.control, .option])))
    }

    /// Delete no longer removes the shortcut while recording: Remove is the one way.
    @Test func deleteIsAnOrdinaryKey() {
        #expect(ShortcutRules.evaluate(keyCode: delete, modifiers: []) == .blocked(.init(.delete), .needsModifiers))
    }

    @Test func applesStandardShortcutsAreBlockedWithTheirMeaning() {
        guard case .blocked(_, .reserved(let print)) = ShortcutRules.evaluate(keyCode: p, modifiers: [.command]) else {
            Issue.record("⌘P should be blocked")
            return
        }
        #expect(print.meaning == "Print")
        #expect(print.scope == .apps)
        guard case .blocked(_, .reserved(let spotlight)) = ShortcutRules.evaluate(keyCode: space, modifiers: [.command]) else {
            Issue.record("⌘Space should be blocked")
            return
        }
        #expect(spotlight.scope == .macOS)
        guard case .blocked(_, .reserved) = ShortcutRules.evaluate(keyCode: c, modifiers: [.command]) else {
            Issue.record("⌘C should be blocked")
            return
        }
    }

    @Test func shortcutsMacOSReportsAreBlocked() {
        let system: Set<HotKey> = [HotKey(.init(.k, modifiers: [.control, .option]))]
        #expect(ShortcutRules.evaluate(keyCode: k, modifiers: [.control, .option], systemShortcuts: system) == .blocked(.init(.k, modifiers: [.control, .option]), .system))
    }

    @Test func plainKeysOptionAloneAndOneModifierAreBlocked() {
        #expect(ShortcutRules.evaluate(keyCode: p, modifiers: []) == .blocked(.init(.p), .needsModifiers))
        #expect(ShortcutRules.evaluate(keyCode: p, modifiers: [.shift]) == .blocked(.init(.p, modifiers: [.shift]), .needsModifiers))
        #expect(ShortcutRules.evaluate(keyCode: p, modifiers: [.option]) == .blocked(.init(.p, modifiers: [.option]), .typesCharacter))
        #expect(ShortcutRules.evaluate(keyCode: k, modifiers: [.control]) == .blocked(.init(.k, modifiers: [.control]), .oneModifier))
        #expect(ShortcutRules.evaluate(keyCode: k, modifiers: [.command, .shift]) == .blocked(.init(.k, modifiers: [.command, .shift]), .oneModifier))
    }

    @Test func functionKeysWorkAlone() {
        #expect(ShortcutRules.evaluate(keyCode: f5, modifiers: []) == .accept(.init(.f5)))
    }

    @Test func theDefaultPassesTheRules() {
        #expect(ShortcutRules.check(.amainarDefault) == .accept(.amainarDefault))
    }
}

private extension KeyboardShortcuts.Name {
    static let modelTest = Self("shortcutModelTest")
}

@MainActor
@Suite(.serialized)
struct ShortcutModelTests {
    private let name = KeyboardShortcuts.Name.modelTest
    private let p = 35, k = 40, escape = 53

    private func withModel(
        initial: KeyboardShortcuts.Shortcut? = .amainarDefault,
        system: Set<HotKey> = [],
        conflict: MenuConflict? = nil,
        _ body: (ShortcutModel) async throws -> Void
    ) async rethrows {
        KeyboardShortcuts.setShortcut(initial, for: name)
        announced = []
        defer {
            KeyboardShortcuts.setShortcut(nil, for: name)
            UserDefaults.standard.removeObject(forKey: "KeyboardShortcuts_\(name.rawValue)")
        }
        let model = ShortcutModel(name: name)
        model.systemShortcuts = { system }
        model.findMenuConflict = { _ in conflict }
        model.beep = {}
        model.announce = { announced.append($0) }
        defer { model.cancelRecording() }
        try await body(model)
    }

    /// What VoiceOver was asked to say, in order.
    private var announced: [String] {
        get { Self.announcements }
        nonmutating set { Self.announcements = newValue }
    }
    private static var announcements: [String] = []

    private var stored: KeyboardShortcuts.Shortcut? { KeyboardShortcuts.getShortcut(for: name) }

    @Test func commandPIsBlockedAndEscKeepsTheDefault() async {
        await withModel { model in
            model.startRecording()
            model.handle(keyCode: p, modifiers: [.command])
            #expect(model.isRecording)
            #expect(model.notice == .error("⌘P is Print in most apps. Try another, or press Esc to keep ⌃⌥⌘P."))
            #expect(announced == ["⌘P is Print in most apps. Try another, or press Esc to keep ⌃⌥⌘P."])
            #expect(stored == .amainarDefault)

            model.handle(keyCode: escape, modifiers: [])
            #expect(!model.isRecording)
            #expect(model.notice == nil)
            #expect(stored == .amainarDefault)
            #expect(model.shortcut == .amainarDefault)
        }
    }

    @Test func blockedShortcutsSayWhy() async {
        await withModel { model in
            model.startRecording()
            let cases: [(keyCode: Int, modifiers: NSEvent.ModifierFlags, why: String)] = [
                (49, .command, "⌘Space is used by macOS for Spotlight."),
                (124, .control, "⌃→ is used by macOS for moving between spaces."),
                (k, [], "K would trigger while you type."),
                (k, .command, "Many apps use ⌘K, so it would stop working in them."),
            ]
            for test in cases {
                model.handle(keyCode: test.keyCode, modifiers: test.modifiers)
                #expect(model.notice == .error("\(test.why) Try another, or press Esc to keep ⌃⌥⌘P."))
            }
            #expect(model.isRecording)
        }
    }

    /// A Settings pane switch hides the view without closing the window.
    @Test func leavingThePaneCancelsRecording() async {
        await withModel { model in
            model.startRecording()
            NotificationCenter.default.post(name: ShortcutModel.stopRecording, object: nil)
            #expect(!model.isRecording)
            #expect(stored == .amainarDefault)
        }
    }

    @Test func escRestoresThePreviousShortcut() async {
        let previous = KeyboardShortcuts.Shortcut(.k, modifiers: [.control, .option, .command])
        await withModel(initial: previous) { model in
            model.startRecording()
            model.handle(keyCode: escape, modifiers: [])
            #expect(!model.isRecording)
            #expect(stored == previous)
        }
    }

    @Test func aConflictInARunningAppIsSavedWithAWarning() async throws {
        try await withModel(conflict: MenuConflict(appName: "Finder")) { model in
            model.startRecording()
            model.handle(keyCode: p, modifiers: [.option, .command])
            #expect(!model.isRecording)
            #expect(stored == .init(.p, modifiers: [.option, .command]))
            try await waitFor { model.notice != nil }
            #expect(model.notice == .warning("Finder also uses ⌥⌘P. Amainar will use it instead, so it will stop working in Finder."))
            #expect(announced == ["Finder also uses ⌥⌘P. Amainar will use it instead, so it will stop working in Finder."])
        }
    }

    @Test func anUnidentifiedAppGetsTheGenericWarning() async throws {
        try await withModel(conflict: MenuConflict(appName: nil)) { model in
            model.startRecording()
            model.handle(keyCode: p, modifiers: [.option, .command])
            try await waitFor { model.notice != nil }
            #expect(model.notice == .warning("Another app also uses ⌥⌘P. Amainar will use it instead, so it will stop working there."))
        }
    }

    @Test func recordingAgainClearsTheWarning() async throws {
        try await withModel(conflict: MenuConflict(appName: "Finder")) { model in
            model.startRecording()
            model.handle(keyCode: p, modifiers: [.option, .command])
            try await waitFor { model.notice != nil }
            model.startRecording()
            #expect(model.notice == nil)
        }
    }

    @Test func removeThenUseDefault() async {
        await withModel { model in
            model.remove()
            #expect(stored == nil)
            #expect(model.shortcut == nil)
            model.useDefault()
            #expect(stored == .amainarDefault)
            #expect(!model.isRecording)
        }
    }

    @Test func useDefaultFollowsTheRules() async {
        await withModel(initial: nil, system: [HotKey(.amainarDefault)]) { model in
            model.useDefault()
            #expect(model.isRecording)
            #expect(model.notice == .error("⌃⌥⌘P is a macOS shortcut. Try another, or press Esc to cancel."))
            #expect(stored == nil)
        }
    }

    @Test func removeIsIgnoredWhileRecording() async {
        await withModel { model in
            model.startRecording()
            model.remove()
            #expect(stored == .amainarDefault)
        }
    }

    /// End to end: a real key event reaches the model while it is recording.
    @Test func recordsAPressedShortcut() async throws {
        try await withModel { model in
            let window = TestWindows.make(.init(x: 0, y: 0, width: 200, height: 100))
            defer { window.close() }

            model.startRecording()
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.control, .option, .command],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "k", charactersIgnoringModifiers: "k", isARepeat: false, keyCode: UInt16(k)
            ))
            NSApp.postEvent(event, atStart: false)
            try await waitFor { !model.isRecording }
            #expect(stored == .init(.k, modifiers: [.control, .option, .command]))
        }
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        for _ in 0..<50 where !condition() {
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
