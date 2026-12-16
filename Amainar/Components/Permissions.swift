import AppKit
import ApplicationServices
import CoreGraphics
import SwiftUI

enum PermissionState: Equatable {
    case allowed
    case missing
    /// Allowed in System Settings, but macOS applies it only once Amainar reopens.
    case needsReopen
}

@MainActor
enum Permissions {
    enum Pane: String {
        case accessibility = "Privacy_Accessibility"
        case screenRecording = "Privacy_ScreenCapture"
    }

    static var hasAccessibility: Bool { AXIsProcessTrusted() }
    /// Whether this process can capture the screen now. macOS caches the answer until Amainar reopens.
    static var hasScreenRecording: Bool { CGPreflightScreenCaptureAccess() }

    static var accessibilityState: PermissionState { hasAccessibility ? .allowed : .missing }

    static var screenRecordingState: PermissionState {
        let live = otherWindowTitlesReadable()
        if live == false { return .missing }
        if hasScreenRecording { return .allowed }
        return live == true ? .needsReopen : .missing
    }

    /// Screen Recording as System Settings has it right now. Other apps' window titles are readable only with
    /// the permission, and unlike `CGPreflightScreenCaptureAccess` that is checked on every call. Only whether a
    /// title is there is read, never the title. Nil when no other app has a window to tell.
    private static func otherWindowTitlesReadable() -> Bool? {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let own = ProcessInfo.processInfo.processIdentifier
        var sawOtherWindow = false
        for window in windows {
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, pid != own,
                  (window[kCGWindowLayer as String] as? Int) == 0 else { continue }
            sawOtherWindow = true
            if window[kCGWindowName as String] != nil { return true }
        }
        return sawOtherWindow ? false : nil
    }

    /// The first time, macOS's own prompt (which adds Amainar to the list and leads to the same pane);
    /// afterwards, straight to the pane in Privacy & Security.
    static func requestOrOpen(_ pane: Pane) {
        let key = pane == .accessibility ? "requestedAccessibility" : "requestedScreenRecording"
        if UserDefaults.standard.bool(forKey: key) {
            openSystemSettings(pane)
            return
        }
        UserDefaults.standard.set(true, forKey: key)
        switch pane {
        case .accessibility:
            // "AXTrustedCheckOptionPrompt" == kAXTrustedCheckOptionPrompt (a global var Swift 6 won't touch).
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        case .screenRecording:
            _ = CGRequestScreenCaptureAccess()
        }
    }

    static func openSystemSettings(_ pane: Pane) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane.rawValue)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Screen Recording often takes effect only after the app restarts.
    static func relaunch() {
        let task = Process()
        task.executableURL = URL(filePath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.7; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        try? task.run()
        NSApp.terminate(nil)
    }
}

/// Both permissions as they are right now, shared by every window that shows them and the menu bar icon.
@MainActor
@Observable
final class PermissionStatus: NSObject {
    static let shared = PermissionStatus()

    private(set) var accessibility = Permissions.accessibilityState
    private(set) var screenRecording = Permissions.screenRecordingState

    func refresh() {
        refreshAccessibility()
        let screenRecording = Permissions.screenRecordingState
        if screenRecording != self.screenRecording { self.screenRecording = screenRecording }
    }

    func refreshAccessibility() {
        let accessibility = Permissions.accessibilityState
        if accessibility != self.accessibility { self.accessibility = accessibility }
    }

    /// Keeps Accessibility current while Amainar runs, for the menu bar icon: macOS tells every app when the
    /// Accessibility list changes, and a light poll catches what that misses.
    func watchAccessibility() {
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(accessibilityListChanged),
            name: Notification.Name("com.apple.accessibility.api"), object: nil,
            suspensionBehavior: .deliverImmediately
        )
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshAccessibility() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func accessibilityListChanged() {
        // Posted a moment before `AXIsProcessTrusted` has the new answer.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.refreshAccessibility() }
    }
}

/// The Accessibility and Screen Recording rows. They update by themselves (`LiveRefresh`), e.g. on coming back
/// from System Settings.
struct PermissionRows: View {
    var status = PermissionStatus.shared

    var body: some View {
        PermissionRow(
            title: Copy.Permissions.accessibility,
            allowedCaption: Copy.Permissions.accessibilityAllowed,
            missingCaption: Copy.Permissions.accessibilityMissing,
            state: status.accessibility,
            pane: .accessibility
        )
        PermissionRow(
            title: Copy.Permissions.screenRecording,
            allowedCaption: Copy.Permissions.screenRecordingAllowed,
            missingCaption: Copy.Permissions.screenRecordingMissing,
            state: status.screenRecording,
            pane: .screenRecording
        )
    }
}

private struct PermissionRow: View {
    let title: String
    let allowedCaption: String
    let missingCaption: String
    let state: PermissionState
    let pane: Permissions.Pane

    var body: some View {
        LabeledContent {
            switch state {
            case .allowed:
                Label {
                    Text(Copy.Permissions.allowed)
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
                .foregroundStyle(.secondary)
            case .missing:
                Button(Copy.Permissions.openSystemSettings) { Permissions.requestOrOpen(pane) }
            case .needsReopen:
                Button(Copy.Permissions.reopen, action: Permissions.relaunch)
            }
        } label: {
            RowLabel(title: title, caption: caption)
        }
    }

    private var caption: String {
        switch state {
        case .allowed: allowedCaption
        case .missing: missingCaption
        case .needsReopen: Copy.Permissions.needsReopen
        }
    }
}

