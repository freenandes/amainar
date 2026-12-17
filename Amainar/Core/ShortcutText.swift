import AppKit
import Carbon.HIToolbox

/// Shortcut text people can't misread: ⌃ (Control) and ⇧ (Shift) are easy to confuse.
@MainActor
enum ShortcutText {
    /// "Control-Option-Command-P", Apple's style for spelling out shortcuts.
    static func spelledOut(modifiers: NSEvent.ModifierFlags, key: String) -> String {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append(Copy.Shortcut.control) }
        if modifiers.contains(.option) { parts.append(Copy.Shortcut.option) }
        if modifiers.contains(.shift) { parts.append(Copy.Shortcut.shift) }
        if modifiers.contains(.command) { parts.append(Copy.Shortcut.command) }
        parts.append(key)
        return parts.joined(separator: "-")
    }

    static func spelledOut(_ hotKey: HotKey) -> String {
        spelledOut(modifiers: hotKey.modifierFlags, key: keyName(hotKey))
    }

    /// "⌃⌥⌘P (Control-Option-Command-P)"
    static func symbolsAndWords(_ hotKey: HotKey) -> String {
        "\(hotKey.description) (\(spelledOut(hotKey)))"
    }

    /// The key without its modifiers, as macOS menus show it: "P", "Space", "F5", "↩".
    static func keyName(_ hotKey: HotKey) -> String {
        if let special = specialKeys[hotKey.keyCode] { return special.name }
        guard let character = character(forKeyCode: hotKey.keyCode) else { return "#\(hotKey.keyCode)" }
        // Not "SS" for ß.
        let upper = character.uppercased()
        return upper.count == 1 ? upper : character
    }

    /// What `NSMenuItem.keyEquivalent` takes for the key, so a menu shows the shortcut as it's typed.
    static func keyEquivalent(_ hotKey: HotKey) -> String {
        specialKeys[hotKey.keyCode]?.keyEquivalent ?? character(forKeyCode: hotKey.keyCode) ?? ""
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

    /// Keys that type no character, or a blank one: their name, and their menu key equivalent.
    private static let specialKeys: [Int: (name: String, keyEquivalent: String)] = {
        func function(_ key: NSEvent.SpecialKey) -> String { String(Character(key.unicodeScalar)) }
        var keys: [Int: (name: String, keyEquivalent: String)] = [
            kVK_Return: ("↩", "\r"),
            kVK_ANSI_KeypadEnter: ("⌤", function(.enter)),
            kVK_Tab: ("⇥", "\t"),
            kVK_Space: (Copy.Shortcut.space, " "),
            kVK_Delete: ("⌫", function(.backspace)),
            kVK_ForwardDelete: ("⌦", function(.deleteForward)),
            kVK_Escape: ("⎋", "\u{1B}"),
            kVK_ANSI_KeypadClear: ("⌧", function(.clearLine)),
            kVK_Help: ("?⃝", function(.help)),
            kVK_Home: ("↖", function(.home)),
            kVK_End: ("↘", function(.end)),
            kVK_PageUp: ("⇞", function(.pageUp)),
            kVK_PageDown: ("⇟", function(.pageDown)),
            kVK_LeftArrow: ("←", function(.leftArrow)),
            kVK_RightArrow: ("→", function(.rightArrow)),
            kVK_UpArrow: ("↑", function(.upArrow)),
            kVK_DownArrow: ("↓", function(.downArrow)),
        ]
        for (index, keyCode) in ShortcutRules.functionKeys.enumerated() {
            let scalar = Unicode.Scalar(NSEvent.SpecialKey.f1.rawValue + index) ?? " "
            keys[keyCode] = ("F\(index + 1)", String(Character(scalar)))
        }
        return keys
    }()

    /// The character the key types with no modifiers on the current keyboard layout (an ASCII-capable one, as
    /// menus use), or nil when it types none.
    private static func character(forKeyCode keyCode: Int) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData),
              let bytes = CFDataGetBytePtr(Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()) else { return nil }
        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
            UCKeyTranslate(
                layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeyState, characters.count, &length, &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        let character = String(utf16CodeUnits: characters, count: length)
        return character.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)).isEmpty ? nil : character
    }
}
