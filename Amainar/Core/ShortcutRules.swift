import AppKit
import Carbon.HIToolbox

/// A key and modifiers as Carbon reports them: Amainar's shortcut as it's stored and registered, and macOS's own
/// shortcuts. Only ⌘, ⇧, ⌥ and ⌃ count.
struct HotKey: Hashable, Sendable, Codable {
    static let modifierMask = cmdKey | shiftKey | optionKey | controlKey
    /// ⌃⌥⌘P: three modifiers, so apps rarely use it.
    static let amainarDefault = HotKey(kVK_ANSI_P, [.control, .option, .command])

    let keyCode: Int
    let modifiers: Int

    /// The names KeyboardShortcuts stored them under, so a shortcut saved by an earlier version carries over.
    private enum CodingKeys: String, CodingKey {
        case keyCode = "carbonKeyCode"
        case modifiers = "carbonModifiers"
    }

    init(keyCode: Int, carbonModifiers: Int) {
        self.keyCode = keyCode
        self.modifiers = carbonModifiers & Self.modifierMask
    }

    init(_ keyCode: Int, _ modifiers: NSEvent.ModifierFlags = []) {
        self.init(keyCode: keyCode, carbonModifiers: modifiers.carbon)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            keyCode: try container.decode(Int.self, forKey: .keyCode),
            carbonModifiers: try container.decode(Int.self, forKey: .modifiers)
        )
    }

    var modifierFlags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(carbon: modifiers) }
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
    case blocked(HotKey, ShortcutBlock)
    case accept(HotKey)
}

enum ShortcutRules {
    /// F1–F20, in order. They work without modifiers.
    static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    /// `systemShortcuts`: the shortcuts macOS currently reports as its own (`SystemShortcuts.current()`).
    static func evaluate(keyCode: Int, modifiers rawModifiers: NSEvent.ModifierFlags, systemShortcuts: Set<HotKey> = []) -> ShortcutVerdict {
        let modifiers = rawModifiers.intersection([.command, .control, .option, .shift])
        if modifiers.isEmpty && keyCode == kVK_Escape { return .cancel }
        return check(HotKey(keyCode, modifiers), systemShortcuts: systemShortcuts)
    }

    /// The same rules for a shortcut that wasn't typed ("Use default").
    static func check(_ hotKey: HotKey, systemShortcuts: Set<HotKey> = []) -> ShortcutVerdict {
        if let entry = ReservedShortcuts.entry(for: hotKey) { return .blocked(hotKey, .reserved(entry)) }
        if systemShortcuts.contains(hotKey) { return .blocked(hotKey, .system) }
        if functionKeys.contains(hotKey.keyCode) { return .accept(hotKey) }

        let modifiers = hotKey.modifierFlags
        if modifiers.isSubset(of: [.shift]) { return .blocked(hotKey, .needsModifiers) }
        if modifiers.isSubset(of: [.option, .shift]) { return .blocked(hotKey, .typesCharacter) }
        let held = [NSEvent.ModifierFlags.command, .control, .option].filter { modifiers.contains($0) }
        if held.count < 2 { return .blocked(hotKey, .oneModifier) }
        return .accept(hotKey)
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

    private static func app(_ key: Int, _ modifiers: NSEvent.ModifierFlags, _ meaning: String) -> Entry {
        Entry(hotKey: HotKey(key, modifiers), meaning: meaning, scope: .apps)
    }

    /// `meaning` completes "<keys> is used by macOS for …": lowercase, except names (Spotlight, Mission Control).
    private static func system(_ key: Int, _ modifiers: NSEvent.ModifierFlags, _ meaning: String) -> Entry {
        Entry(hotKey: HotKey(key, modifiers), meaning: meaning, scope: .macOS)
    }

    static let all: [Entry] = [
        app(kVK_ANSI_A, .command, String(localized: "Select All")),
        app(kVK_ANSI_B, .command, String(localized: "Bold")),
        app(kVK_ANSI_C, .command, String(localized: "Copy")),
        app(kVK_ANSI_E, .command, String(localized: "Use Selection for Find")),
        app(kVK_ANSI_F, .command, String(localized: "Find")),
        app(kVK_ANSI_G, .command, String(localized: "Find Next")),
        app(kVK_ANSI_G, [.shift, .command], String(localized: "Find Previous")),
        app(kVK_ANSI_H, .command, String(localized: "Hide")),
        app(kVK_ANSI_H, [.option, .command], String(localized: "Hide Others")),
        app(kVK_ANSI_I, .command, String(localized: "Italic")),
        app(kVK_ANSI_J, .command, String(localized: "Jump to Selection")),
        app(kVK_ANSI_M, .command, String(localized: "Minimize")),
        app(kVK_ANSI_M, [.option, .command], String(localized: "Minimize All")),
        app(kVK_ANSI_N, .command, String(localized: "New")),
        app(kVK_ANSI_N, [.shift, .command], String(localized: "New Folder")),
        app(kVK_ANSI_O, .command, String(localized: "Open")),
        app(kVK_ANSI_P, .command, String(localized: "Print")),
        app(kVK_ANSI_P, [.shift, .command], String(localized: "Page Setup")),
        app(kVK_ANSI_Q, .command, String(localized: "Quit")),
        app(kVK_ANSI_R, .command, String(localized: "Reload")),
        app(kVK_ANSI_S, .command, String(localized: "Save")),
        app(kVK_ANSI_S, [.shift, .command], String(localized: "Duplicate")),
        app(kVK_ANSI_S, [.option, .shift, .command], String(localized: "Save As")),
        app(kVK_ANSI_T, .command, String(localized: "New Tab")),
        app(kVK_ANSI_U, .command, String(localized: "Underline")),
        app(kVK_ANSI_V, .command, String(localized: "Paste")),
        app(kVK_ANSI_V, [.option, .shift, .command], String(localized: "Paste and Match Style")),
        app(kVK_ANSI_W, .command, String(localized: "Close")),
        app(kVK_ANSI_W, [.option, .command], String(localized: "Close All")),
        app(kVK_ANSI_X, .command, String(localized: "Cut")),
        app(kVK_ANSI_Z, .command, String(localized: "Undo")),
        app(kVK_ANSI_Z, [.shift, .command], String(localized: "Redo")),
        app(kVK_ANSI_Comma, .command, String(localized: "Settings")),
        app(kVK_ANSI_Period, .command, String(localized: "Cancel")),
        app(kVK_ANSI_Slash, [.shift, .command], String(localized: "Help")),
        app(kVK_ANSI_LeftBracket, .command, String(localized: "Back")),
        app(kVK_ANSI_RightBracket, .command, String(localized: "Forward")),
        app(kVK_ANSI_Equal, .command, String(localized: "Zoom In")),
        app(kVK_ANSI_Minus, .command, String(localized: "Zoom Out")),
        app(kVK_ANSI_0, .command, String(localized: "Actual Size")),
        app(kVK_ANSI_F, [.control, .command], String(localized: "Full Screen")),
        app(kVK_Space, [.control, .command], String(localized: "Emoji & Symbols")),
        system(kVK_Tab, .command, String(localized: "switching apps")),
        system(kVK_ANSI_Grave, .command, String(localized: "switching windows")),
        system(kVK_Space, .command, String(localized: "Spotlight")),
        system(kVK_Space, [.option, .command], String(localized: "searching in Finder")),
        system(kVK_Escape, [.option, .command], String(localized: "force quitting apps")),
        system(kVK_ANSI_Q, [.control, .command], String(localized: "locking the screen")),
        system(kVK_ANSI_Q, [.shift, .command], String(localized: "logging out")),
        system(kVK_ANSI_Q, [.option, .shift, .command], String(localized: "logging out")),
        system(kVK_ANSI_D, [.option, .command], String(localized: "showing or hiding the Dock")),
        system(kVK_ANSI_3, [.shift, .command], String(localized: "screenshots")),
        system(kVK_ANSI_4, [.shift, .command], String(localized: "screenshots")),
        system(kVK_ANSI_5, [.shift, .command], String(localized: "screenshots")),
        system(kVK_ANSI_3, [.control, .shift, .command], String(localized: "screenshots")),
        system(kVK_ANSI_4, [.control, .shift, .command], String(localized: "screenshots")),
        system(kVK_UpArrow, .control, String(localized: "Mission Control")),
        system(kVK_DownArrow, .control, String(localized: "App Exposé")),
        system(kVK_LeftArrow, .control, String(localized: "moving between spaces")),
        system(kVK_RightArrow, .control, String(localized: "moving between spaces")),
    ]
}

extension NSEvent.ModifierFlags {
    /// Carbon modifier bits.
    var carbon: Int {
        var result = 0
        if contains(.command) { result |= cmdKey }
        if contains(.shift) { result |= shiftKey }
        if contains(.option) { result |= optionKey }
        if contains(.control) { result |= controlKey }
        return result
    }

    init(carbon: Int) {
        self = []
        if carbon & cmdKey != 0 { insert(.command) }
        if carbon & shiftKey != 0 { insert(.shift) }
        if carbon & optionKey != 0 { insert(.option) }
        if carbon & controlKey != 0 { insert(.control) }
    }
}
