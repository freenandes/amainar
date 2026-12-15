import AppKit
import Carbon.HIToolbox

/// Amainar's global shortcut: stored in UserDefaults and registered with Carbon's `RegisterEventHotKey`, which is
/// public API and needs no event tap or permission.
///
/// It's unregistered while a new one is being recorded, and while one of Amainar's menus is open: Carbon would hold
/// the press until the menu closes, and the menu would take ⌃P as "move up". The press is caught from the menu's
/// event queue instead, as KeyboardShortcuts did.
@MainActor
enum GlobalShortcut {
    /// Posted whenever the stored shortcut changes.
    static let didChange = Notification.Name("AmainarShortcutDidChange")
    /// The key KeyboardShortcuts stored it under, so a shortcut saved by an earlier version carries over.
    static let defaultsKey = "KeyboardShortcuts_togglePause"
    /// "AMNR": tells Amainar's hotkey events from any other.
    private nonisolated static let signature: OSType = 0x414D_4E52

    private static var onPress: (() -> Void)?
    private static var registered: EventHotKeyRef?
    private static var isPaused = false
    private static var trackingMenu: NSMenu?
    private static var observers: [NSObjectProtocol] = []

    /// The default until the user changes it; nil once they remove it.
    static func current(in defaults: UserDefaults = .standard) -> HotKey? {
        _ = ShortcutLabels.shared.revision
        guard let stored = defaults.object(forKey: defaultsKey) else { return .amainarDefault }
        // Removing it stores `false`, as KeyboardShortcuts did.
        guard let json = stored as? String else { return nil }
        return (try? JSONDecoder().decode(HotKey.self, from: Data(json.utf8))) ?? .amainarDefault
    }

    /// Stores `hotKey` (nil removes the shortcut) and registers it in its place.
    static func set(_ hotKey: HotKey?, in defaults: UserDefaults = .standard) {
        if let hotKey, let json = try? JSONEncoder().encode(hotKey) {
            defaults.set(String(decoding: json, as: UTF8.self), forKey: defaultsKey)
        } else {
            defaults.set(false, forKey: defaultsKey)
        }
        update()
        ShortcutLabels.shared.changed()
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    /// Registers the shortcut; `action` runs on the main thread at each press.
    static func start(_ action: @escaping () -> Void) {
        guard onPress == nil else { return }
        onPress = action
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // On the dispatcher, as the hotkey itself: it gets events during modal alerts too. Called on the main thread.
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
            var id = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &id
            )
            guard status == noErr, id.signature == GlobalShortcut.signature else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { GlobalShortcut.onPress?() }
            return noErr
        }, 1, &pressed, nil, nil)
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { notification in
                // Delivered on the main queue, where the menu lives.
                nonisolated(unsafe) let menu = notification.object as? NSMenu
                MainActor.assumeIsolated { menuTracking(menu) }
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { menuTracking(nil) }
            },
        ]
        let menuKeys = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeSources.rawValue, true, 0) { _, _ in
            MainActor.assumeIsolated { catchPressInMenu() }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), menuKeys, CFRunLoopMode(RunLoop.Mode.eventTracking.rawValue as CFString))
        update()
    }

    /// While recording, pressing the current shortcut records it instead of opening Amainar.
    static func pause(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        update()
    }

    private static func menuTracking(_ menu: NSMenu?) {
        guard (menu == nil) != (trackingMenu == nil) else { return }
        trackingMenu = menu
        update()
    }

    /// The shortcut pressed while a menu is open closes the menu, then works as usual.
    private static func catchPressInMenu() {
        guard let menu = trackingMenu, !isPaused, let hotKey = current(),
              let event = NSApp.nextEvent(matching: .keyDown, until: nil, inMode: .default, dequeue: false),
              HotKey(Int(event.keyCode), event.modifierFlags) == hotKey else { return }
        _ = NSApp.nextEvent(matching: .keyDown, until: nil, inMode: .default, dequeue: true)
        menu.cancelTracking()
        onPress?()
    }

    private static func update() {
        if let registered { UnregisterEventHotKey(registered) }
        registered = nil
        guard onPress != nil, !isPaused, trackingMenu == nil, let hotKey = current() else { return }
        let status = RegisterEventHotKey(
            UInt32(hotKey.keyCode), UInt32(hotKey.modifiers), EventHotKeyID(signature: signature, id: 1),
            GetEventDispatcherTarget(), 0, &registered
        )
        if status != noErr {
            registered = nil
            Log.hotkey.notice("shortcut \(ShortcutText.spelledOut(hotKey), privacy: .public) not registered: \(status, privacy: .public)")
        }
    }
}

extension HotKey {
    /// "⌃⌥⌘P", with the key as the current keyboard layout labels it. A view showing it redraws when the
    /// layout changes.
    @MainActor var description: String {
        _ = ShortcutLabels.shared.revision
        return ShortcutText.symbols(modifierFlags) + ShortcutText.keyName(self)
    }
}

/// Changes when the stored shortcut or the keyboard layout does. `GlobalShortcut.current()` and
/// `HotKey.description` read it, so every view showing the shortcut redraws with the right keys.
@MainActor
@Observable
final class ShortcutLabels: NSObject {
    static let shared = ShortcutLabels()
    private(set) var revision = 0

    override private init() {
        super.init()
        // At once, even while Amainar isn't the active app, which is when people switch layouts.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(layoutChanged),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    func changed() { revision += 1 }

    @objc private func layoutChanged() {
        changed()
        Log.hotkey.notice("keyboard layout changed: shortcut reads \(GlobalShortcut.current()?.description ?? "none", privacy: .public)")
    }
}

/// Diagnostics for the shortcut. Logs only the shortcut Amainar stores, never other keys.
@MainActor
enum ShortcutLog {
    static func start() {
        Log.hotkey.notice("shortcut is \(GlobalShortcut.current()?.description ?? "none", privacy: .public)")
        NotificationCenter.default.addObserver(forName: GlobalShortcut.didChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let shortcut = GlobalShortcut.current()
                Log.hotkey.notice("shortcut set to \(shortcut.map { ShortcutText.spelledOut($0) } ?? "none", privacy: .public)")
            }
        }
    }
}

enum ShortcutMigration {
    private static let key = "migratedShortcutToControlOptionCommandP"
    /// The first default (two modifiers).
    private static let oldDefault = HotKey(kVK_ANSI_P, [.control, .option])

    /// Moves people still on the old default to the new one, once. A shortcut they chose is kept.
    @MainActor
    static func run(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        if GlobalShortcut.current() == oldDefault {
            GlobalShortcut.set(.amainarDefault)
        }
    }
}
