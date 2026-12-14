import AppKit
import Testing
@testable import Amainar

@MainActor
struct ConfirmationTests {
    /// Cancel is the prominent default; Delete is a plain secondary button, not red.
    @Test func cancelIsTheDefaultAndDeleteIsSecondary() {
        let alert = Confirmation.destructiveAlert(message: "Delete all history?", informative: "", action: "Delete")
        let cancel = alert.buttons[0], delete = alert.buttons[1]
        #expect(cancel.title == "Cancel")
        #expect(cancel.keyEquivalent == "\r")
        #expect(delete.title == "Delete")
        #expect(delete.keyEquivalent.isEmpty)
        #expect(!delete.hasDestructiveAction)
    }

    /// Return and Esc both cancel the sheet; only a click on Delete confirms.
    @Test(arguments: [(36 as UInt16, "\r"), (53, "\u{1B}")])
    func keysCancel(keyCode: UInt16, characters: String) async throws {
        let confirmed = try await presentInWindow { alert in
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: alert.window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
            ))
            NSApp.postEvent(event, atStart: false)
        }
        #expect(confirmed == false)
    }

    @Test func clickingDeleteConfirms() async throws {
        let confirmed = try await presentInWindow { alert in alert.buttons[1].performClick(nil) }
        #expect(confirmed == true)
    }

    /// Shows the confirmation as a sheet on a window, does `act` once it's up, returns the answer (nil if it hung).
    private func presentInWindow(_ act: @escaping @MainActor (NSAlert) throws -> Void) async throws -> Bool? {
        let window = TestWindows.make()
        defer { window.close() }

        let alert = Confirmation.destructiveAlert(message: "Delete all history?", informative: "", action: "Delete")
        TestWindows.hide(alert)
        var answer: Bool?
        Confirmation.present(alert, on: window) { answer = $0 }
        try await Task.sleep(for: .milliseconds(500))
        try act(alert)
        for _ in 0..<20 where answer == nil {
            try await Task.sleep(for: .milliseconds(100))
        }
        if answer == nil { window.endSheet(alert.window, returnCode: .abort) }
        return answer
    }
}
