import AppKit
import Carbon.HIToolbox

/// Secure keyboard input (password fields, Terminal's "Secure Keyboard Entry") hides keystrokes from
/// other apps and can stop global shortcuts from working. macOS sometimes leaves it on after the
/// screen is locked, held by loginwindow.
@MainActor
enum SecureInput {
    struct Holder {
        let name: String
        var isLoginWindow: Bool { name.lowercased() == "loginwindow" }
    }

    static func currentHolder() -> Holder? {
        guard IsSecureEventInputEnabled() else { return nil }
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let pid = (session?["kCGSSessionSecureInputPID"] as? NSNumber)?.int32Value
        let name = pid.flatMap { NSRunningApplication(processIdentifier: $0)?.localizedName }
            ?? pid.flatMap(processName)
            ?? Copy.SecureInput.anotherApp
        return Holder(name: name)
    }

    static func explanation(for holder: Holder) -> String {
        if holder.isLoginWindow {
            return Copy.SecureInput.heldByLoginWindow
        }
        return Copy.SecureInput.heldBy(holder.name)
    }

    private static func processName(_ pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 256)
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(length)), as: UTF8.self)
    }
}
