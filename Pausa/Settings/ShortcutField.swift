import AppKit
import Combine
import KeyboardShortcuts
import SwiftUI

/// Click to change Pausa's shortcut, then press the new keys. Esc cancels; Delete removes it.
///
/// Pausa's own field instead of KeyboardShortcuts' recorder, which on recent macOS says "Record Shortcut"
/// while it is actually waiting for keys, and whose ✕ could leave the old shortcut working.
/// Keys are only read while the field is waiting, and only inside Pausa's own window.
struct ShortcutField: View {
    let name: KeyboardShortcuts.Name
    var onChange: ((KeyboardShortcuts.Shortcut?) -> Void)?

    @State private var recording: ShortcutRecording

    init(name: KeyboardShortcuts.Name, onChange: ((KeyboardShortcuts.Shortcut?) -> Void)? = nil) {
        self.name = name
        self.onChange = onChange
        _recording = State(initialValue: ShortcutRecording(name: name))
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button(action: toggle) {
                    Text(title)
                        .frame(minWidth: 150)
                        .foregroundStyle(recording.isWaiting ? Color.accentColor : .primary)
                }
                .help(recording.isWaiting ? "Press the new keys. Esc cancels." : "Click, then press the new keys")
                if recording.shortcut != nil, !recording.isWaiting {
                    Button {
                        recording.clear()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("Remove the shortcut")
                    .accessibilityLabel("Remove the shortcut")
                }
            }
            if let hint = recording.hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(recording.hintIsWarning ? .orange : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.trailing)
            }
        }
        .onAppear { recording.onChange = onChange }
        .onDisappear { recording.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in recording.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in recording.stop() }
        .onReceive(NotificationCenter.default.publisher(for: ShortcutRecording.shortcutDidChange)) { _ in recording.refresh() }
    }

    private var title: String {
        if recording.isWaiting { return "Press new shortcut…" }
        return recording.shortcut?.description ?? "Click to set"
    }

    private func toggle() {
        recording.isWaiting ? recording.stop() : recording.start()
    }
}

@MainActor
@Observable
final class ShortcutRecording {
    /// Posted by KeyboardShortcuts whenever a stored shortcut changes.
    static let shortcutDidChange = Notification.Name("KeyboardShortcuts_shortcutByNameDidChange")

    let name: KeyboardShortcuts.Name
    private(set) var shortcut: KeyboardShortcuts.Shortcut?
    private(set) var isWaiting = false
    private(set) var hint: String?
    private(set) var hintIsWarning = false
    @ObservationIgnored var onChange: ((KeyboardShortcuts.Shortcut?) -> Void)?
    @ObservationIgnored private var monitor: Any?

    init(name: KeyboardShortcuts.Name) {
        self.name = name
        shortcut = KeyboardShortcuts.getShortcut(for: name)
    }

    func start() {
        guard !isWaiting else { return }
        isWaiting = true
        show("Press the new keys — Esc cancels. If nothing happens, macOS or another app is using those keys.", warning: false)
        // Otherwise pressing the current shortcut would open Pausa instead of being recorded.
        KeyboardShortcuts.disable(name)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = Int(event.keyCode)
            let modifiers = event.modifierFlags
            MainActor.assumeIsolated { self?.handle(keyCode: keyCode, modifiers: modifiers) }
            return nil // Keys pressed while waiting belong to the field.
        }
        Log.hotkey.notice("shortcut field is waiting for keys")
    }

    func stop() {
        guard isWaiting else { return }
        isWaiting = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        KeyboardShortcuts.enable(name)
        hint = nil
        Log.hotkey.notice("shortcut field stopped waiting")
    }

    func clear() {
        stop()
        save(nil)
    }

    func refresh() {
        shortcut = KeyboardShortcuts.getShortcut(for: name)
    }

    /// One keypress while waiting.
    func handle(keyCode: Int, modifiers: NSEvent.ModifierFlags) {
        switch ShortcutCapture.interpret(keyCode: keyCode, modifiers: modifiers) {
        case .cancel:
            stop()
        case .clear:
            clear()
        case .needsTwoModifiers:
            NSSound.beep()
            show("Hold two of ⌘ Command, ⌃ Control and ⌥ Option, for example ⌃⌥⌘P. With one, apps lose their own shortcuts (⌘C would stop copying).", warning: true)
        case .optionAlone:
            NSSound.beep()
            show("Option alone types special characters (⌥P types π). Add ⌘ Command or ⌃ Control.", warning: true)
        case .accept(let new):
            save(new)
            stop()
        }
    }

    private func save(_ new: KeyboardShortcuts.Shortcut?) {
        KeyboardShortcuts.setShortcut(new, for: name)
        shortcut = KeyboardShortcuts.getShortcut(for: name)
        onChange?(shortcut)
    }

    private func show(_ text: String, warning: Bool) {
        hint = text
        hintIsWarning = warning
    }
}
