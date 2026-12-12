import AppKit

/// Confirmations for actions that can't be undone, shown as a sheet on the window they came from.
/// Cancel is the default (Return and Esc both cancel) and the destructive button is red,
/// so a stray Return never deletes anything.
@MainActor
enum Confirmation {
    static func destructiveAlert(message: String, informative: String, action: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = informative
        alert.alertStyle = .warning
        let cancel = alert.addButton(withTitle: "Cancel")   // first button: the default, answers Return
        cancel.keyEquivalent = "\r"
        let destructive = alert.addButton(withTitle: action)
        destructive.keyEquivalent = ""
        destructive.hasDestructiveAction = true
        return alert
    }

    /// Slides the alert down from `window`; `completion(true)` only if the destructive button was clicked.
    static func present(_ alert: NSAlert, on window: NSWindow, completion: @escaping (Bool) -> Void) {
        // Cancel already answers Return, so Esc is handled here.
        let cancel = alert.buttons.first
        let alertWindow = alert.window
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53, event.window === alertWindow,
                  event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty else { return event }
            MainActor.assumeIsolated { cancel?.performClick(nil) }
            return nil
        }
        alert.beginSheetModal(for: window) { response in
            if let monitor { NSEvent.removeMonitor(monitor) }
            completion(response == .alertSecondButtonReturn)
        }
    }
}
