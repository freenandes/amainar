import AppKit
import KeyboardShortcuts
import Testing
@testable import Pausa

struct ShortcutCaptureTests {
    private let p = 35, k = 40, c = 8, v = 9, q = 12, a = 0, escape = 53, delete = 51, f5 = 96

    @Test func acceptsTwoOrMoreOfCommandControlOption() {
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.control, .option, .command]) == .accept(.init(.p, modifiers: [.control, .option, .command])))
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.control, .option]) == .accept(.init(.p, modifiers: [.control, .option])))
        #expect(ShortcutCapture.interpret(keyCode: k, modifiers: [.command, .option, .shift]) == .accept(.init(.k, modifiers: [.command, .option, .shift])))
    }

    @Test func ignoresCapsLockAndFn() {
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.control, .option, .capsLock, .function]) == .accept(.init(.p, modifiers: [.control, .option])))
    }

    @Test func plainKeysAndShiftNeedModifiers() {
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: []) == .needsTwoModifiers)
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.shift]) == .needsTwoModifiers)
    }

    /// A global shortcut takes its keys from every app: ⌘C, ⌘V and ⌘Q would stop working everywhere.
    @Test func oneModifierIsRefused() {
        for key in [c, v, q] {
            #expect(ShortcutCapture.interpret(keyCode: key, modifiers: [.command]) == .needsTwoModifiers)
        }
        #expect(ShortcutCapture.interpret(keyCode: k, modifiers: [.command, .shift]) == .needsTwoModifiers)
        #expect(ShortcutCapture.interpret(keyCode: c, modifiers: [.control]) == .needsTwoModifiers)
        #expect(ShortcutCapture.interpret(keyCode: a, modifiers: [.control, .shift]) == .needsTwoModifiers)
    }

    @Test func optionAloneIsForTyping() {
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.option]) == .optionAlone)
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.option, .shift]) == .optionAlone)
    }

    @Test func escapeCancelsAndDeleteClears() {
        #expect(ShortcutCapture.interpret(keyCode: escape, modifiers: []) == .cancel)
        #expect(ShortcutCapture.interpret(keyCode: delete, modifiers: []) == .clear)
        #expect(ShortcutCapture.interpret(keyCode: escape, modifiers: [.control, .option]) == .accept(.init(.escape, modifiers: [.control, .option])))
    }

    @Test func functionKeysWorkAloneOrWithAnyModifier() {
        #expect(ShortcutCapture.interpret(keyCode: f5, modifiers: []) == .accept(.init(.f5)))
        #expect(ShortcutCapture.interpret(keyCode: f5, modifiers: [.command]) == .accept(.init(.f5, modifiers: [.command])))
    }
}

private extension KeyboardShortcuts.Name {
    static let fieldTest = Self("fieldTest")
}

@MainActor
@Suite(.serialized)
struct ShortcutRecordingTests {
    private let name = KeyboardShortcuts.Name.fieldTest

    private func withCleanShortcut(_ body: () async throws -> Void) async rethrows {
        KeyboardShortcuts.setShortcut(.init(.p, modifiers: [.control, .option, .command]), for: name)
        defer {
            KeyboardShortcuts.setShortcut(nil, for: name)
            UserDefaults.standard.removeObject(forKey: "KeyboardShortcuts_\(name.rawValue)")
        }
        try await body()
    }

    @Test func clearRemovesTheShortcut() async {
        await withCleanShortcut {
            let recording = ShortcutRecording(name: name)
            var reported: KeyboardShortcuts.Shortcut?? = .none
            recording.onChange = { reported = .some($0) }
            recording.clear()
            #expect(KeyboardShortcuts.getShortcut(for: name) == nil)
            #expect(recording.shortcut == nil)
            #expect(reported == .some(nil))
        }
    }

    @Test func rejectedKeysKeepWaitingWithAHint() async {
        await withCleanShortcut {
            let recording = ShortcutRecording(name: name)
            recording.start()
            defer { recording.stop() }
            recording.handle(keyCode: 35, modifiers: [.option])
            #expect(recording.isWaiting)
            #expect(recording.hintIsWarning)
            recording.handle(keyCode: 8, modifiers: [.command]) // ⌘C
            #expect(recording.isWaiting)
            #expect(recording.hintIsWarning)
            #expect(KeyboardShortcuts.getShortcut(for: name) == .init(.p, modifiers: [.control, .option, .command]))
        }
    }

    @Test func escapeKeepsTheOldShortcut() async {
        await withCleanShortcut {
            let recording = ShortcutRecording(name: name)
            recording.start()
            recording.handle(keyCode: 53, modifiers: [])
            #expect(!recording.isWaiting)
            #expect(recording.hint == nil)
            #expect(KeyboardShortcuts.getShortcut(for: name) == .init(.p, modifiers: [.control, .option, .command]))
        }
    }

    /// End to end: a real key event reaches the field while it is waiting.
    @Test func recordsAPressedShortcut() async throws {
        try await withCleanShortcut {
            let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }

            let recording = ShortcutRecording(name: name)
            recording.start()
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.control, .option, .command],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "k", charactersIgnoringModifiers: "k", isARepeat: false, keyCode: 40
            ))
            NSApp.postEvent(event, atStart: false)
            try await Task.sleep(for: .milliseconds(300))

            #expect(!recording.isWaiting)
            #expect(KeyboardShortcuts.getShortcut(for: name) == .init(.k, modifiers: [.control, .option, .command]))
        }
    }
}
