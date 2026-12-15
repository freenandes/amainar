import AppKit
import Carbon.HIToolbox
import Testing
@testable import Amainar

@MainActor
struct ShortcutTextTests {
    @Test func spellsOutInAppleOrder() {
        let shortcut = HotKey(kVK_ANSI_P, [.command, .shift, .option, .control])
        #expect(ShortcutText.spelledOut(shortcut) == "Control-Option-Shift-Command-P")
    }

    @Test func distinguishesControlFromShift() {
        #expect(ShortcutText.spelledOut(modifiers: [.control, .option, .command], key: "P") == "Control-Option-Command-P")
        #expect(ShortcutText.spelledOut(modifiers: [.shift, .option, .command], key: "P") == "Option-Shift-Command-P")
    }

    @Test func symbolsAndWords() {
        let shortcut = HotKey.amainarDefault
        #expect(ShortcutText.symbolsAndWords(shortcut) == "⌃⌥⌘P (Control-Option-Command-P)")
    }

    @Test func namesKeysThatTypeNoCharacter() {
        #expect(HotKey(kVK_Space, [.control, .option]).description == "⌃⌥Space")
        #expect(HotKey(kVK_Return, [.control, .option]).description == "⌃⌥↩")
        #expect(HotKey(kVK_F5).description == "F5")
        #expect(HotKey(kVK_F20).description == "F20")
        #expect(HotKey(kVK_LeftArrow, [.control, .command]).description == "⌃⌘←")
        #expect(HotKey(kVK_ForwardDelete, [.control, .command]).description == "⌃⌘⌦")
        #expect(ShortcutText.spelledOut(HotKey(kVK_Space, [.control, .option])) == "Control-Option-Space")
    }

    /// The key a layout types: these tests run on a Latin layout, where P is P.
    @Test func namesLetterKeysByTheCurrentLayout() {
        #expect(ShortcutText.keyName(.amainarDefault) == "P")
        #expect(ShortcutText.keyName(HotKey(kVK_ANSI_Keypad5)) == "5")
    }

    @Test func menuKeyEquivalents() {
        #expect(ShortcutText.keyEquivalent(.amainarDefault) == "p")
        #expect(ShortcutText.keyEquivalent(HotKey(kVK_Space)) == " ")
        #expect(ShortcutText.keyEquivalent(HotKey(kVK_Return)) == "\r")
        #expect(ShortcutText.keyEquivalent(HotKey(kVK_F1)) == String(Character(NSEvent.SpecialKey.f1.unicodeScalar)))
        #expect(ShortcutText.keyEquivalent(HotKey(kVK_F12)) == String(Character(NSEvent.SpecialKey.f12.unicodeScalar)))
        #expect(ShortcutText.keyEquivalent(HotKey(kVK_UpArrow)) == String(Character(NSEvent.SpecialKey.upArrow.unicodeScalar)))
    }
}

@MainActor
@Suite(.serialized)
struct GlobalShortcutStorageTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "GlobalShortcutStorageTests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    /// What KeyboardShortcuts saved before Amainar stored the shortcut itself: it carries over as is.
    @Test func readsWhatKeyboardShortcutsStored() throws {
        try withDefaults { defaults in
            defaults.set(#"{"carbonKeyCode":40,"carbonModifiers":6400}"#, forKey: GlobalShortcut.defaultsKey)
            #expect(GlobalShortcut.current(in: defaults) == HotKey(kVK_ANSI_K, [.control, .option, .command]))
            defaults.set(false, forKey: GlobalShortcut.defaultsKey)
            #expect(GlobalShortcut.current(in: defaults) == nil)
        }
    }

    @Test func nothingStoredIsTheDefaultAndGarbageToo() throws {
        try withDefaults { defaults in
            #expect(GlobalShortcut.current(in: defaults) == .amainarDefault)
            defaults.set("not json", forKey: GlobalShortcut.defaultsKey)
            #expect(GlobalShortcut.current(in: defaults) == .amainarDefault)
        }
    }

    @Test func storesInTheSameFormatAndAnnouncesIt() throws {
        try withDefaults { defaults in
            nonisolated(unsafe) var notified = 0
            let observer = NotificationCenter.default.addObserver(forName: GlobalShortcut.didChange, object: nil, queue: nil) { _ in notified += 1 }
            defer { NotificationCenter.default.removeObserver(observer) }

            let shortcut = HotKey(kVK_F5, [.shift])
            GlobalShortcut.set(shortcut, in: defaults)
            let json = try #require(defaults.string(forKey: GlobalShortcut.defaultsKey))
            let fields = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Int])
            #expect(fields == ["carbonKeyCode": kVK_F5, "carbonModifiers": shiftKey])
            #expect(GlobalShortcut.current(in: defaults) == shortcut)

            GlobalShortcut.set(nil, in: defaults)
            #expect(defaults.object(forKey: GlobalShortcut.defaultsKey) as? Bool == false)
            #expect(GlobalShortcut.current(in: defaults) == nil)
            #expect(notified == 2)
        }
    }

    /// Caps Lock, Fn and other bits never count.
    @Test func keepsOnlyTheFourModifiers() {
        #expect(HotKey(keyCode: kVK_ANSI_P, carbonModifiers: 6400 | alphaLock | (1 << 17)) == .amainarDefault)
    }
}
