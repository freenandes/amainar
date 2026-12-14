import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Opens or closes the bird's-eye view. Default: ⌃⌥⌘P (three modifiers, so apps rarely use it).
    static let togglePause = Self("togglePause", default: .amainarDefault)
}

extension KeyboardShortcuts.Shortcut {
    /// ⌃⌥⌘P: three modifiers, so apps rarely use it.
    static let amainarDefault = Self(.p, modifiers: [.control, .option, .command])
}

/// Diagnostics for the shortcut. Logs only the shortcut Amainar stores, never other keys.
@MainActor
enum ShortcutLog {
    static func start() {
        Log.hotkey.notice("shortcut is \(KeyboardShortcuts.getShortcut(for: .togglePause)?.description ?? "none", privacy: .public)")
        NotificationCenter.default.addObserver(forName: ShortcutModel.shortcutDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let shortcut = KeyboardShortcuts.getShortcut(for: .togglePause)
                Log.hotkey.notice("shortcut set to \(shortcut.map { ShortcutText.spelledOut($0) } ?? "none", privacy: .public)")
            }
        }
    }
}

enum ShortcutMigration {
    private static let key = "migratedShortcutToControlOptionCommandP"
    /// The first default (two modifiers).
    private static let oldDefault = KeyboardShortcuts.Shortcut(.p, modifiers: [.control, .option])

    /// Moves people still on the old default to the new one, once. A shortcut they chose is kept.
    static func run(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        if KeyboardShortcuts.getShortcut(for: .togglePause) == oldDefault {
            KeyboardShortcuts.setShortcut(.amainarDefault, for: .togglePause)
        }
    }
}
