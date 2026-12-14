import AppKit
import KeyboardShortcuts
import Testing
@testable import Amainar

@MainActor
struct ShortcutTextTests {
    @Test func spellsOutInAppleOrder() {
        let shortcut = KeyboardShortcuts.Shortcut(.p, modifiers: [.command, .shift, .option, .control])
        #expect(ShortcutText.spelledOut(shortcut) == "Control-Option-Shift-Command-P")
    }

    @Test func distinguishesControlFromShift() {
        #expect(ShortcutText.spelledOut(modifiers: [.control, .option, .command], key: "P") == "Control-Option-Command-P")
        #expect(ShortcutText.spelledOut(modifiers: [.shift, .option, .command], key: "P") == "Option-Shift-Command-P")
    }

    @Test func symbolsAndWords() {
        let shortcut = KeyboardShortcuts.Shortcut(.p, modifiers: [.control, .option, .command])
        #expect(ShortcutText.symbolsAndWords(shortcut) == "⌃⌥⌘P (Control-Option-Command-P)")
    }
}
