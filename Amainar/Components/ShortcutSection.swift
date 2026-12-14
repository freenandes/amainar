import AppKit
import KeyboardShortcuts
import SwiftUI

/// The keyboard shortcut component's state, shared by Settings and onboarding.
///
/// Keys are read only while recording, and only inside Amainar's own windows (a local event monitor;
/// no event tap). The shortcut stored in KeyboardShortcuts changes only when one is accepted, so Esc
/// always keeps the previous one exactly.
@MainActor
@Observable
final class ShortcutModel {
    enum Notice: Equatable {
        /// Accepted: Amainar now takes the keys from another app.
        case warning(String)
        /// Blocked: recording goes on, the previous shortcut stays.
        case error(String)

        var text: String {
            switch self {
            case .warning(let text), .error(let text): text
            }
        }
    }

    /// Posted by KeyboardShortcuts whenever a stored shortcut changes.
    static let shortcutDidChange = Notification.Name("KeyboardShortcuts_shortcutByNameDidChange")
    /// The recording view went out of sight without leaving its window (a Settings pane switch): the recording
    /// is cancelled, as on Esc.
    static let stopRecording = Notification.Name("AmainarStopShortcutRecording")

    let name: KeyboardShortcuts.Name
    let defaultShortcut: KeyboardShortcuts.Shortcut
    private(set) var shortcut: KeyboardShortcuts.Shortcut?
    private(set) var isRecording = false
    /// Modifiers held right now while recording, so you can see it's listening.
    private(set) var pressedModifiers: NSEvent.ModifierFlags = []
    private(set) var notice: Notice?

    /// Shortcuts macOS reports as its own, read when recording starts.
    @ObservationIgnored var systemShortcuts: () -> Set<HotKey> = SystemShortcuts.current
    /// A running app with the same shortcut in its menus.
    @ObservationIgnored var findMenuConflict: @MainActor (KeyboardShortcuts.Shortcut) async -> MenuConflict? = MenuConflicts.find
    /// Feedback when keys are refused, and VoiceOver announcements. Tests turn both off.
    @ObservationIgnored var beep: () -> Void = { NSSound.beep() }
    @ObservationIgnored var announce: (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
    @ObservationIgnored private var reserved: Set<HotKey> = []
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var stopObserver: NSObjectProtocol?
    @ObservationIgnored private var conflictTask: Task<Void, Never>?

    init(name: KeyboardShortcuts.Name = .togglePause, defaultShortcut: KeyboardShortcuts.Shortcut = .amainarDefault) {
        self.name = name
        self.defaultShortcut = defaultShortcut
        shortcut = KeyboardShortcuts.getShortcut(for: name)
    }

    func startRecording() {
        guard !isRecording else { return }
        conflictTask?.cancel()
        notice = nil
        reserved = systemShortcuts()
        pressedModifiers = []
        isRecording = true
        // Otherwise pressing the current shortcut would open Amainar instead of being recorded.
        KeyboardShortcuts.disable(name)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            let isKeyDown = event.type == .keyDown
            let keyCode = Int(event.keyCode)
            let modifiers = event.modifierFlags
            MainActor.assumeIsolated {
                if isKeyDown {
                    self?.handle(keyCode: keyCode, modifiers: modifiers)
                } else {
                    self?.modifiersChanged(modifiers)
                }
            }
            return isKeyDown ? nil : event // Keys pressed while recording belong to the button.
        }
        stopObserver = NotificationCenter.default.addObserver(forName: Self.stopRecording, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancelRecording() }
        }
        Log.hotkey.notice("shortcut recording started")
    }

    /// Esc, a click elsewhere or the window going away: the previous shortcut stays, exactly as it was.
    func cancelRecording() {
        guard isRecording else { return }
        stopRecording()
        notice = nil
    }

    /// One keypress while recording.
    func handle(keyCode: Int, modifiers: NSEvent.ModifierFlags) {
        guard isRecording else { return }
        switch ShortcutRules.evaluate(keyCode: keyCode, modifiers: modifiers, systemShortcuts: reserved) {
        case .cancel:
            cancelRecording()
        case .blocked(let rejected, let reason):
            block(rejected, reason)
        case .accept(let new):
            accept(new)
        }
    }

    func remove() {
        guard !isRecording else { return }
        conflictTask?.cancel()
        notice = nil
        KeyboardShortcuts.setShortcut(nil, for: name)
        refresh()
    }

    /// Follows the same rules as typing the default.
    func useDefault() {
        guard !isRecording else { return }
        switch ShortcutRules.check(defaultShortcut, systemShortcuts: systemShortcuts()) {
        case .accept(let new):
            accept(new)
        case .blocked(let rejected, let reason):
            startRecording()
            block(rejected, reason)
        case .cancel:
            break
        }
    }

    /// The stored shortcut changed (here, or in the other window).
    func refresh() {
        let stored = KeyboardShortcuts.getShortcut(for: name)
        if stored != shortcut {
            shortcut = stored
            if !isRecording { notice = nil }
        }
    }

    /// The button's text while recording: what's held, or a prompt.
    var recordingTitle: String {
        let held = ShortcutText.symbols(pressedModifiers)
        return held.isEmpty ? Copy.Shortcut.pressKeys : held
    }

    private func modifiersChanged(_ modifiers: NSEvent.ModifierFlags) {
        guard isRecording else { return }
        pressedModifiers = modifiers.intersection([.command, .control, .option, .shift])
    }

    private func accept(_ new: KeyboardShortcuts.Shortcut) {
        stopRecording()
        notice = nil
        KeyboardShortcuts.setShortcut(new, for: name)
        refresh()
        conflictTask = Task { [weak self, findMenuConflict] in
            let conflict = await findMenuConflict(new)
            guard let self, let conflict, !Task.isCancelled, shortcut == new, !isRecording else { return }
            let keys = new.description
            show(.warning(conflict.appName.map { Copy.Shortcut.conflict(app: $0, keys: keys) }
                ?? Copy.Shortcut.conflictUnknownApp(keys: keys)))
        }
    }

    private func block(_ rejected: KeyboardShortcuts.Shortcut, _ reason: ShortcutBlock) {
        beep()
        let keys = rejected.description
        let why = switch reason {
        case .reserved(let entry) where entry.scope == .apps: Copy.Shortcut.reservedInApps(keys: keys, meaning: entry.meaning)
        case .reserved(let entry): Copy.Shortcut.reservedInMacOS(keys: keys, meaning: entry.meaning)
        case .system: Copy.Shortcut.reservedBySystem(keys: keys)
        case .needsModifiers: Copy.Shortcut.needsModifiers(keys: keys)
        case .typesCharacter: Copy.Shortcut.typesCharacter(keys: keys)
        case .oneModifier: Copy.Shortcut.oneModifier(keys: keys)
        }
        let next = shortcut.map { Copy.Shortcut.tryAnotherOrKeep($0.description) } ?? Copy.Shortcut.tryAnotherOrCancel
        show(.error("\(why) \(next)"))
    }

    /// Shown, and spoken by VoiceOver as it appears.
    private func show(_ notice: Notice) {
        self.notice = notice
        announce(notice.text)
    }

    private func stopRecording() {
        isRecording = false
        pressedModifiers = []
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let stopObserver { NotificationCenter.default.removeObserver(stopObserver) }
        stopObserver = nil
        KeyboardShortcuts.enable(name)
        Log.hotkey.notice("shortcut recording stopped")
    }
}

/// The keyboard shortcut rows: the shortcut, then Remove (or "Use default" when there's none).
/// Settings shows both; onboarding leaves out Remove.
struct ShortcutRows: View {
    var showsRemove = true
    @State private var model = ShortcutModel()

    var body: some View {
        Group {
            shortcutRow
            defaultOrRemoveRow
        }
        .onDisappear { model.cancelRecording() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in model.cancelRecording() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in model.cancelRecording() }
        .onReceive(NotificationCenter.default.publisher(for: ShortcutModel.shortcutDidChange)) { _ in model.refresh() }
    }

    @ViewBuilder
    private var shortcutRow: some View {
        if model.shortcut == nil && !model.isRecording {
            LabeledContent {
                Button(Copy.Shortcut.set) { model.startRecording() }
            } label: {
                RowLabel(title: Copy.Shortcut.noneTitle, caption: Copy.Shortcut.noneCaption)
            }
        } else {
            LabeledContent {
                HStack(spacing: 8) {
                    noticeIcon
                    recordButton
                }
            } label: {
                RowLabel(
                    title: Copy.Shortcut.title,
                    caption: caption,
                    // While recording the row keeps one height, whatever the caption says.
                    reservedCaption: model.isRecording ? Copy.Shortcut.recordingCaption : nil
                )
            }
        }
    }

    @ViewBuilder
    private var defaultOrRemoveRow: some View {
        if model.shortcut == nil {
            LabeledContent {
                Button(Copy.Shortcut.useDefault) { model.useDefault() }
                    .disabled(model.isRecording)
            } label: {
                RowLabel(title: Copy.Shortcut.useDefaultTitle(model.defaultShortcut.description))
            }
        } else if showsRemove {
            LabeledContent {
                Button(Copy.Shortcut.remove) { model.remove() }
                    .disabled(model.isRecording)
            } label: {
                RowLabel(title: Copy.Shortcut.removeTitle)
            }
        }
    }

    private var caption: String {
        if let notice = model.notice { return notice.text }
        return model.isRecording ? Copy.Shortcut.recordingCaption : Copy.Shortcut.caption
    }

    @ViewBuilder
    private var noticeIcon: some View {
        switch model.notice {
        case .warning:
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .accessibilityLabel(Copy.Shortcut.warningLabel)
        case .error:
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
                .accessibilityLabel(Copy.Shortcut.errorLabel)
        case nil where model.isRecording:
            // Holds the icon's place, so an error appearing doesn't move the button or rewrap the caption.
            Image(systemName: "exclamationmark.circle.fill").hidden().accessibilityHidden(true)
        case nil:
            EmptyView()
        }
    }

    private var recordButton: some View {
        Button {
            model.isRecording ? model.cancelRecording() : model.startRecording()
        } label: {
            Text(model.isRecording ? model.recordingTitle : (model.shortcut?.description ?? ""))
                .frame(minWidth: 72)
                .foregroundStyle(model.isRecording ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        }
        .accessibilityLabel(model.isRecording
            ? Copy.Shortcut.pressKeys
            : (model.shortcut.map { ShortcutText.spelledOut($0) } ?? ""))
        .accessibilityHint(Copy.Shortcut.buttonHint)
    }
}
