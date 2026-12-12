import AppKit
import KeyboardShortcuts
import Testing
@testable import Pausa

struct ShortcutCaptureTests {
    private let p = 35, k = 40, escape = 53, delete = 51, f5 = 96

    @Test func acceptsCombinationsWithCommandOrControl() {
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.control, .option, .command]) == .accept(.init(.p, modifiers: [.control, .option, .command])))
        #expect(ShortcutCapture.interpret(keyCode: k, modifiers: [.command, .shift]) == .accept(.init(.k, modifiers: [.command, .shift])))
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.control, .option]) == .accept(.init(.p, modifiers: [.control, .option])))
    }

    @Test func ignoresCapsLockAndFn() {
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.control, .option, .capsLock, .function]) == .accept(.init(.p, modifiers: [.control, .option])))
    }

    @Test func plainKeysAndShiftNeedAModifier() {
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: []) == .needsModifier)
        #expect(ShortcutCapture.interpret(keyCode: p, modifiers: [.shift]) == .needsModifier)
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

    @Test func functionKeysWorkAlone() {
        #expect(ShortcutCapture.interpret(keyCode: f5, modifiers: []) == .accept(.init(.f5)))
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
