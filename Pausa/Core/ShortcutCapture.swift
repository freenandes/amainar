import AppKit
import KeyboardShortcuts

/// What a keypress means while the shortcut field is waiting for a new shortcut.
enum ShortcutCapture: Equatable {
    case cancel
    case clear
    /// A plain key (or Shift + key): it would fire every time you type it.
    case needsModifier
    /// Option (± Shift) alone types special characters, e.g. ⌥P is π.
    case optionAlone
    case accept(KeyboardShortcuts.Shortcut)

    private static let escape = 53
    private static let delete = 51
    private static let forwardDelete = 117
    /// F1–F20, which work without modifiers.
    private static let functionKeys: Set<Int> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]

    static func interpret(keyCode: Int, modifiers rawModifiers: NSEvent.ModifierFlags) -> ShortcutCapture {
        let modifiers = rawModifiers.intersection([.command, .control, .option, .shift])
        if modifiers.isEmpty {
            if keyCode == escape { return .cancel }
            if keyCode == delete || keyCode == forwardDelete { return .clear }
            if functionKeys.contains(keyCode) { return accept(keyCode, modifiers) }
            return .needsModifier
        }
        if modifiers == .shift { return .needsModifier }
        if modifiers.isSubset(of: [.option, .shift]) { return .optionAlone }
        return accept(keyCode, modifiers)
    }

    private static func accept(_ keyCode: Int, _ modifiers: NSEvent.ModifierFlags) -> ShortcutCapture {
        .accept(KeyboardShortcuts.Shortcut(carbonKeyCode: keyCode, carbonModifiers: modifiers.carbon))
    }
}

private extension NSEvent.ModifierFlags {
    /// Carbon modifier bits, as KeyboardShortcuts stores them.
    var carbon: Int {
        var result = 0
        if contains(.command) { result |= 256 }   // cmdKey
        if contains(.shift) { result |= 512 }     // shiftKey
        if contains(.option) { result |= 2048 }   // optionKey
        if contains(.control) { result |= 4096 }  // controlKey
        return result
    }
}
