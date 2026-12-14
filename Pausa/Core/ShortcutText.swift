import AppKit
import KeyboardShortcuts

/// Shortcut text people can't misread: ⌃ (Control) and ⇧ (Shift) are easy to confuse.
@MainActor
enum ShortcutText {
    /// "Control-Option-Command-P", Apple's style for spelling out shortcuts.
    static func spelledOut(modifiers: NSEvent.ModifierFlags, key: String) -> String {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("Control") }
        if modifiers.contains(.option) { parts.append("Option") }
        if modifiers.contains(.shift) { parts.append("Shift") }
        if modifiers.contains(.command) { parts.append("Command") }
        parts.append(key)
        return parts.joined(separator: "-")
    }

    static func spelledOut(_ shortcut: KeyboardShortcuts.Shortcut) -> String {
        spelledOut(modifiers: shortcut.modifiers, key: keyName(shortcut))
    }

    /// "⌃⌥⌘P (Control-Option-Command-P)"
    static func symbolsAndWords(_ shortcut: KeyboardShortcuts.Shortcut) -> String {
        "\(shortcut.description) (\(spelledOut(shortcut)))"
    }

    static var current: KeyboardShortcuts.Shortcut? {
        KeyboardShortcuts.getShortcut(for: .togglePause)
    }

    /// The key without its modifiers, e.g. "P".
    static func keyName(_ shortcut: KeyboardShortcuts.Shortcut) -> String {
        shortcut.description.filter { !"⌃⌥⇧⌘".contains($0) }
    }

    /// Held modifiers in Apple's order, e.g. "⌃⌥⌘".
    nonisolated static func symbols(_ modifiers: NSEvent.ModifierFlags) -> String {
        var result = ""
        if modifiers.contains(.control) { result += "⌃" }
        if modifiers.contains(.option) { result += "⌥" }
        if modifiers.contains(.shift) { result += "⇧" }
        if modifiers.contains(.command) { result += "⌘" }
        return result
    }
}
