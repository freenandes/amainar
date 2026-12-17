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
        app(kVK_ANSI_A, .command, Copy.MenuItems.selectAll),
        app(kVK_ANSI_B, .command, Copy.MenuItems.bold),
        app(kVK_ANSI_C, .command, Copy.MenuItems.copy),
        app(kVK_ANSI_E, .command, Copy.MenuItems.useSelectionForFind),
        app(kVK_ANSI_F, .command, Copy.MenuItems.find),
        app(kVK_ANSI_G, .command, Copy.MenuItems.findNext),
        app(kVK_ANSI_G, [.shift, .command], Copy.MenuItems.findPrevious),
        app(kVK_ANSI_H, .command, Copy.MenuItems.hide),
        app(kVK_ANSI_H, [.option, .command], Copy.MenuItems.hideOthers),
        app(kVK_ANSI_I, .command, Copy.MenuItems.italic),
        app(kVK_ANSI_J, .command, Copy.MenuItems.jumpToSelection),
        app(kVK_ANSI_M, .command, Copy.MenuItems.minimize),
        app(kVK_ANSI_M, [.option, .command], Copy.MenuItems.minimizeAll),
        app(kVK_ANSI_N, .command, Copy.MenuItems.new),
        app(kVK_ANSI_N, [.shift, .command], Copy.MenuItems.newFolder),
        app(kVK_ANSI_O, .command, Copy.MenuItems.open),
        app(kVK_ANSI_P, .command, Copy.MenuItems.print),
        app(kVK_ANSI_P, [.shift, .command], Copy.MenuItems.pageSetup),
        app(kVK_ANSI_Q, .command, Copy.MenuItems.quit),
        app(kVK_ANSI_R, .command, Copy.MenuItems.reload),
        app(kVK_ANSI_S, .command, Copy.MenuItems.save),
        app(kVK_ANSI_S, [.shift, .command], Copy.MenuItems.duplicate),
        app(kVK_ANSI_S, [.option, .shift, .command], Copy.MenuItems.saveAs),
        app(kVK_ANSI_T, .command, Copy.MenuItems.newTab),
        app(kVK_ANSI_U, .command, Copy.MenuItems.underline),
        app(kVK_ANSI_V, .command, Copy.MenuItems.paste),
        app(kVK_ANSI_V, [.option, .shift, .command], Copy.MenuItems.pasteAndMatchStyle),
        app(kVK_ANSI_W, .command, Copy.MenuItems.close),
        app(kVK_ANSI_W, [.option, .command], Copy.MenuItems.closeAll),
        app(kVK_ANSI_X, .command, Copy.MenuItems.cut),
        app(kVK_ANSI_Z, .command, Copy.MenuItems.undo),
        app(kVK_ANSI_Z, [.shift, .command], Copy.MenuItems.redo),
        app(kVK_ANSI_Comma, .command, Copy.MenuItems.settings),
        app(kVK_ANSI_Period, .command, Copy.MenuItems.cancel),
        app(kVK_ANSI_Slash, [.shift, .command], Copy.MenuItems.help),
        app(kVK_ANSI_LeftBracket, .command, Copy.MenuItems.back),
        app(kVK_ANSI_RightBracket, .command, Copy.MenuItems.forward),
        app(kVK_ANSI_Equal, .command, Copy.MenuItems.zoomIn),
        app(kVK_ANSI_Minus, .command, Copy.MenuItems.zoomOut),
        app(kVK_ANSI_0, .command, Copy.MenuItems.actualSize),
        app(kVK_ANSI_F, [.control, .command], Copy.MenuItems.fullScreen),
        app(kVK_Space, [.control, .command], Copy.MenuItems.emojiAndSymbols),
        system(kVK_Tab, .command, Copy.SystemShortcuts.switchingApps),
        system(kVK_ANSI_Grave, .command, Copy.SystemShortcuts.switchingWindows),
        system(kVK_Space, .command, Copy.SystemShortcuts.spotlight),
        system(kVK_Space, [.option, .command], Copy.SystemShortcuts.searchingInFinder),
        system(kVK_Escape, [.option, .command], Copy.SystemShortcuts.forceQuittingApps),
        system(kVK_ANSI_Q, [.control, .command], Copy.SystemShortcuts.lockingTheScreen),
        system(kVK_ANSI_Q, [.shift, .command], Copy.SystemShortcuts.loggingOut),
        system(kVK_ANSI_Q, [.option, .shift, .command], Copy.SystemShortcuts.loggingOut),
        system(kVK_ANSI_D, [.option, .command], Copy.SystemShortcuts.showingOrHidingTheDock),
        system(kVK_ANSI_3, [.shift, .command], Copy.SystemShortcuts.screenshots),
        system(kVK_ANSI_4, [.shift, .command], Copy.SystemShortcuts.screenshots),
        system(kVK_ANSI_5, [.shift, .command], Copy.SystemShortcuts.screenshots),
        system(kVK_ANSI_3, [.control, .shift, .command], Copy.SystemShortcuts.screenshots),
        system(kVK_ANSI_4, [.control, .shift, .command], Copy.SystemShortcuts.screenshots),
        system(kVK_UpArrow, .control, Copy.SystemShortcuts.missionControl),
        system(kVK_DownArrow, .control, Copy.SystemShortcuts.appExpose),
        system(kVK_LeftArrow, .control, Copy.SystemShortcuts.movingBetweenSpaces),
        system(kVK_RightArrow, .control, Copy.SystemShortcuts.movingBetweenSpaces),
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
