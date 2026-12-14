import AppKit
import KeyboardShortcuts

/// A key and modifiers as Carbon reports them (what KeyboardShortcuts stores, and what macOS lists for its own
/// shortcuts). Only ⌘, ⇧, ⌥ and ⌃ count.
struct HotKey: Hashable, Sendable {
    static let modifierMask = 256 | 512 | 2048 | 4096 // cmdKey | shiftKey | optionKey | controlKey

    let keyCode: Int
    let modifiers: Int

    init(keyCode: Int, carbonModifiers: Int) {
        self.keyCode = keyCode
        self.modifiers = carbonModifiers & Self.modifierMask
    }

    init(_ shortcut: KeyboardShortcuts.Shortcut) {
        self.init(keyCode: shortcut.carbonKeyCode, carbonModifiers: shortcut.carbonModifiers)
    }
}

/// Why a shortcut can't be Amainar's. Recording goes on and the previous shortcut stays.
enum ShortcutBlock: Equatable, Sendable {
    /// A plain key, or Shift alone: it would fire while you type.
    case needsModifiers
    /// Option (± Shift) alone types special characters (⌥P is π).
    case typesCharacter
    /// One of ⌘, ⌃ and ⌥: a global shortcut takes those keys from every app.
    case oneModifier
    /// One of Apple's standard shortcuts, with what it does.
    case reserved(ReservedShortcuts.Entry)
    /// macOS reports it as one of its own shortcuts (System Settings › Keyboard › Keyboard Shortcuts).
    case system
}

/// What a keypress means while the shortcut button is recording. Pure, so it's unit-tested.
enum ShortcutVerdict: Equatable, Sendable {
    case cancel
    case blocked(KeyboardShortcuts.Shortcut, ShortcutBlock)
    case accept(KeyboardShortcuts.Shortcut)
}

enum ShortcutRules {
    private static let escape = 53
    /// F1–F20 work without modifiers.
    private static let functionKeys: Set<Int> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]

    /// `systemShortcuts`: the shortcuts macOS currently reports as its own (`SystemShortcuts.current()`).
    static func evaluate(keyCode: Int, modifiers rawModifiers: NSEvent.ModifierFlags, systemShortcuts: Set<HotKey> = []) -> ShortcutVerdict {
        let modifiers = rawModifiers.intersection([.command, .control, .option, .shift])
        if modifiers.isEmpty && keyCode == escape { return .cancel }
        let shortcut = KeyboardShortcuts.Shortcut(carbonKeyCode: keyCode, carbonModifiers: modifiers.carbon)
        return check(shortcut, systemShortcuts: systemShortcuts)
    }

    /// The same rules for a shortcut that wasn't typed ("Use default").
    static func check(_ shortcut: KeyboardShortcuts.Shortcut, systemShortcuts: Set<HotKey> = []) -> ShortcutVerdict {
        let hotKey = HotKey(shortcut)
        if let entry = ReservedShortcuts.entry(for: hotKey) { return .blocked(shortcut, .reserved(entry)) }
        if systemShortcuts.contains(hotKey) { return .blocked(shortcut, .system) }
        if functionKeys.contains(hotKey.keyCode) { return .accept(shortcut) }

        let modifiers = NSEvent.ModifierFlags(carbon: hotKey.modifiers)
        if modifiers.isSubset(of: [.shift]) { return .blocked(shortcut, .needsModifiers) }
        if modifiers.isSubset(of: [.option, .shift]) { return .blocked(shortcut, .typesCharacter) }
        let held = [NSEvent.ModifierFlags.command, .control, .option].filter { modifiers.contains($0) }
        if held.count < 2 { return .blocked(shortcut, .oneModifier) }
        return .accept(shortcut)
    }
}

/// Apple's standard shortcuts, in apps and in macOS: never accepted as Amainar's, whatever this Mac reports.
/// The one list of them; its words are what the blocked caption says ("⌘P is Print in most apps").
enum ReservedShortcuts {
    enum Scope: Sendable { case apps, macOS }

    struct Entry: Equatable, Sendable {
        let hotKey: HotKey
        let meaning: String
        let scope: Scope
    }

    static func entry(for hotKey: HotKey) -> Entry? {
        all.first { $0.hotKey == hotKey }
    }

    private static func app(_ key: KeyboardShortcuts.Key, _ modifiers: NSEvent.ModifierFlags, _ meaning: String) -> Entry {
        Entry(hotKey: HotKey(.init(key, modifiers: modifiers)), meaning: meaning, scope: .apps)
    }

    /// `meaning` completes "<keys> is used by macOS for …": lowercase, except names (Spotlight, Mission Control).
    private static func system(_ key: KeyboardShortcuts.Key, _ modifiers: NSEvent.ModifierFlags, _ meaning: String) -> Entry {
        Entry(hotKey: HotKey(.init(key, modifiers: modifiers)), meaning: meaning, scope: .macOS)
    }

    static let all: [Entry] = [
        app(.a, .command, String(localized: "Select All")),
        app(.b, .command, String(localized: "Bold")),
        app(.c, .command, String(localized: "Copy")),
        app(.e, .command, String(localized: "Use Selection for Find")),
        app(.f, .command, String(localized: "Find")),
        app(.g, .command, String(localized: "Find Next")),
        app(.g, [.shift, .command], String(localized: "Find Previous")),
        app(.h, .command, String(localized: "Hide")),
        app(.h, [.option, .command], String(localized: "Hide Others")),
        app(.i, .command, String(localized: "Italic")),
        app(.j, .command, String(localized: "Jump to Selection")),
        app(.m, .command, String(localized: "Minimize")),
        app(.m, [.option, .command], String(localized: "Minimize All")),
        app(.n, .command, String(localized: "New")),
        app(.n, [.shift, .command], String(localized: "New Folder")),
        app(.o, .command, String(localized: "Open")),
        app(.p, .command, String(localized: "Print")),
        app(.p, [.shift, .command], String(localized: "Page Setup")),
        app(.q, .command, String(localized: "Quit")),
        app(.r, .command, String(localized: "Reload")),
        app(.s, .command, String(localized: "Save")),
        app(.s, [.shift, .command], String(localized: "Duplicate")),
        app(.s, [.option, .shift, .command], String(localized: "Save As")),
        app(.t, .command, String(localized: "New Tab")),
        app(.u, .command, String(localized: "Underline")),
        app(.v, .command, String(localized: "Paste")),
        app(.v, [.option, .shift, .command], String(localized: "Paste and Match Style")),
        app(.w, .command, String(localized: "Close")),
        app(.w, [.option, .command], String(localized: "Close All")),
        app(.x, .command, String(localized: "Cut")),
        app(.z, .command, String(localized: "Undo")),
        app(.z, [.shift, .command], String(localized: "Redo")),
        app(.comma, .command, String(localized: "Settings")),
        app(.period, .command, String(localized: "Cancel")),
        app(.slash, [.shift, .command], String(localized: "Help")),
        app(.leftBracket, .command, String(localized: "Back")),
        app(.rightBracket, .command, String(localized: "Forward")),
        app(.equal, .command, String(localized: "Zoom In")),
        app(.minus, .command, String(localized: "Zoom Out")),
        app(.zero, .command, String(localized: "Actual Size")),
        app(.f, [.control, .command], String(localized: "Full Screen")),
        app(.space, [.control, .command], String(localized: "Emoji & Symbols")),
        system(.tab, .command, String(localized: "switching apps")),
        system(.backtick, .command, String(localized: "switching windows")),
        system(.space, .command, String(localized: "Spotlight")),
        system(.space, [.option, .command], String(localized: "searching in Finder")),
        system(.escape, [.option, .command], String(localized: "force quitting apps")),
        system(.q, [.control, .command], String(localized: "locking the screen")),
        system(.q, [.shift, .command], String(localized: "logging out")),
        system(.q, [.option, .shift, .command], String(localized: "logging out")),
        system(.d, [.option, .command], String(localized: "showing or hiding the Dock")),
        system(.three, [.shift, .command], String(localized: "screenshots")),
        system(.four, [.shift, .command], String(localized: "screenshots")),
        system(.five, [.shift, .command], String(localized: "screenshots")),
        system(.three, [.control, .shift, .command], String(localized: "screenshots")),
        system(.four, [.control, .shift, .command], String(localized: "screenshots")),
        system(.upArrow, .control, String(localized: "Mission Control")),
        system(.downArrow, .control, String(localized: "App Exposé")),
        system(.leftArrow, .control, String(localized: "moving between spaces")),
        system(.rightArrow, .control, String(localized: "moving between spaces")),
    ]
}

extension NSEvent.ModifierFlags {
    /// Carbon modifier bits, as KeyboardShortcuts stores them.
    var carbon: Int {
        var result = 0
        if contains(.command) { result |= 256 }   // cmdKey
        if contains(.shift) { result |= 512 }     // shiftKey
        if contains(.option) { result |= 2048 }   // optionKey
        if contains(.control) { result |= 4096 }  // controlKey
        return result
    }

    init(carbon: Int) {
        self = []
        if carbon & 256 != 0 { insert(.command) }
        if carbon & 512 != 0 { insert(.shift) }
        if carbon & 2048 != 0 { insert(.option) }
        if carbon & 4096 != 0 { insert(.control) }
    }
}
