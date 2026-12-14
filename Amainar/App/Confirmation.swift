import AppKit

/// Confirmations for actions that can't be undone, shown as a sheet on the window they came from.
/// Cancel is the prominent default (accent color; Return and Esc both cancel) and the action is a plain secondary
/// button, so a stray Return never deletes anything. A deliberate departure from macOS, which would make the
/// action red and the more prominent of the two.
@MainActor
enum Confirmation {
    static func destructiveAlert(message: String, informative: String, action: String, cancelTitle: String = Copy.History.alertCancel) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = informative
        alert.alertStyle = .warning
        let cancel = alert.addButton(withTitle: cancelTitle)   // first button: the default, answers Return
        cancel.keyEquivalent = "\r"
        let destructive = alert.addButton(withTitle: action)
        destructive.keyEquivalent = ""
        // Laid out now, so the sheet's first frame already shows both buttons.
        alert.layout()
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
