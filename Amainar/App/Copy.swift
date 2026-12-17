import Foundation

/// The user-facing copy of the menu bar icon, the settings window, the onboarding window and their shared
/// components, in one place and ready for a String Catalog. Words for shortcuts reserved by macOS and apps live
/// with that list, in `ReservedShortcuts`.
enum Copy {
    /// "like ⌃⌥⌘": the modifiers Amainar recommends, also its default shortcut's.
    static let recommendedModifiers = "⌃⌥⌘"
    static let nothingLeaves = String(localized: "Nothing leaves this Mac.")

    /// "Show open windows" names Amainar's main action everywhere: title case in menus, sentence case in rows.
    enum MenuBar {
        static let name = "Amainar"
        /// What VoiceOver says for the icon while it shows the dot.
        static let nameNeedingAccessibility = String(localized: "Amainar, Accessibility needed")
        static let tooltip = String(localized: "Amainar — click to show open windows, right-click for options")
        static let tooltipNeedingAccessibility = String(localized: "Amainar needs Accessibility — click to finish setup")
        static let showOpenWindows = String(localized: "Show Open Windows")
        static let accessibilityNeeded = String(localized: "Accessibility Needed…")
        static let settings = String(localized: "Settings…")
        static let quit = String(localized: "Quit Amainar")
    }

    enum Settings {
        static let windowTitle = String(localized: "Amainar Settings")
        static let general = String(localized: "General")
        static let privacy = String(localized: "Privacy")
        static let about = String(localized: "About")
    }

    enum About {
        static let name = "Amainar"
        static func version(_ version: String) -> String { String(localized: "Version \(version)") }
        static let summary = String(localized: "Switching apps all day makes it easy to lose the thread. Amainar shows every open window and how long you spent in each, so you can go straight back.")
        static let howTo = String(localized: "How to use it")
        static let openTitle = String(localized: "Show open windows")
        static func openCaption(shortcut: String) -> String { String(localized: "Press \(shortcut) or click the menu bar icon.") }
        static let backTitle = String(localized: "Go back to a window")
        static let backCaption = String(localized: "Click that window's card to return to your task.")
        static let hideTitle = String(localized: "Hide a window or close the view")
        static let hideCaption = String(localized: "Use a card's menu to hide or exclude it. Press Esc to close.")
        static let links = String(localized: "Useful links")
        static let reportBug = String(localized: "Report a bug")
        static let contribute = String(localized: "Contribute")
        static let releaseNotes = String(localized: "Release notes")
        static let copyright = String(localized: "© 2026 Pedro MC Fernandes. MIT License.")
    }

    enum General {
        static let openAtLogin = String(localized: "Open at login")
        /// Names the pane as the Mac shows it: macOS 15 renamed Login Items to Login Items & Extensions.
        static func loginItemError(macOSMajorVersion: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion) -> String {
            let pane = macOSMajorVersion >= 15 ? String(localized: "Login Items & Extensions") : String(localized: "Login Items")
            return String(localized: "Couldn't change this. Try again in System Settings › General › \(pane).")
        }
        static let showThumbnails = String(localized: "Show window thumbnails")
        static let thumbnailsCaption = String(localized: "Amainar captures thumbnails only when you open it, so macOS briefly shows its recording indicator. They stay in memory and are never saved. When off, app icons are shown instead.")
        static let thumbnailsNeedPermission = String(localized: "Needs Screen Recording permission.")
    }

    enum Shortcut {
        static let section = String(localized: "Keyboard shortcut")
        static let title = String(localized: "Show open windows")
        static let caption = String(localized: "Click to set a new shortcut. Use at least three modifier keys, like \(recommendedModifiers), to avoid clashes with other shortcuts.")
        static let recordingCaption = String(localized: "Press the new keys, or Esc to cancel. Use at least three modifier keys, like \(recommendedModifiers), to avoid clashes with other shortcuts.")
        static let pressKeys = String(localized: "Press keys")
        static let removeTitle = String(localized: "Remove shortcut")
        static let remove = String(localized: "Remove")
        static let noneTitle = String(localized: "No shortcut set")
        static let noneCaption = String(localized: "Open Amainar from the menu bar icon.")
        static let set = String(localized: "Set shortcut")
        static func useDefaultTitle(_ keys: String) -> String { String(localized: "Use the default \(keys)") }
        static let useDefault = String(localized: "Use default")
        /// Spoken hint on the shortcut button.
        static let buttonHint = String(localized: "Records a new shortcut.")
        static let warningLabel = String(localized: "Warning")
        static let errorLabel = String(localized: "Shortcut not allowed")

        // Accepted with a warning: the shortcut also appears in the menus of a running app.
        static func conflict(app: String, keys: String) -> String {
            String(localized: "\(app) also uses \(keys). Amainar will use it instead, so it will stop working in \(app).")
        }
        static func conflictUnknownApp(keys: String) -> String {
            String(localized: "Another app also uses \(keys). Amainar will use it instead, so it will stop working there.")
        }

        // Blocked: the first sentence says why, the second how to go on.
        static func reservedInApps(keys: String, meaning: String) -> String {
            String(localized: "\(keys) is \(meaning) in most apps.")
        }
        static func reservedInMacOS(keys: String, meaning: String) -> String {
            String(localized: "\(keys) is used by macOS for \(meaning).")
        }
        static func reservedBySystem(keys: String) -> String {
            String(localized: "\(keys) is a macOS shortcut.")
        }
        static func needsModifiers(keys: String) -> String {
            String(localized: "\(keys) would trigger while you type.")
        }
        static func typesCharacter(keys: String) -> String {
            String(localized: "\(keys) types a special character.")
        }
        static func oneModifier(keys: String) -> String {
            String(localized: "Many apps use \(keys), so it would stop working in them.")
        }
        static func tryAnotherOrKeep(_ previous: String) -> String {
            String(localized: "Try another, or press Esc to keep \(previous).")
        }
        static let tryAnotherOrCancel = String(localized: "Try another, or press Esc to cancel.")
    }

    enum Permissions {
        static let section = String(localized: "Permissions")
        static let accessibility = String(localized: "Accessibility")
        static let accessibilityAllowed = String(localized: "Shows which window you're in and brings it back when you click it.")
        static let accessibilityMissing = String(localized: "Required. Amainar can't see your windows without it.")
        static let screenRecording = String(localized: "Screen Recording")
        static let screenRecordingAllowed = String(localized: "Shows a preview of each window. Optional.")
        static let screenRecordingMissing = String(localized: "Optional. Without it, cards show app icons.")
        static let needsReopen = String(localized: "Allowed. Reopen Amainar to start using it.")
        static let allowed = String(localized: "Allowed")
        static let openSystemSettings = String(localized: "Open System Settings")
        static let reopen = String(localized: "Reopen Amainar")
    }

    enum NeverRecorded {
        static let section = String(localized: "Never recorded")
        static let footer = String(localized: "Amainar never records, captures or shows these apps and windows. Adding an app also deletes its history.")
        static let incognitoWindows = String(localized: "Incognito windows")
        static let incognitoWindowsHelp = String(localized: "Windows that Chrome, Edge, Brave or another Chromium browser says are incognito. Amainar asks each browser once you allow it in Automation settings. Safari and Firefox don't say: add them as apps to leave all their windows out.")
        static let restoreDefaults = String(localized: "Restore Defaults")
        static let add = String(localized: "Add an app")
        static let remove = String(localized: "Remove the selected app")
        static let chooseOther = String(localized: "Choose Other App…")
        static let choosePrompt = String(localized: "Add")
    }

    enum History {
        static let section = String(localized: "History")
        static let title = String(localized: "Focus history")
        static let caption = String(localized: "Which windows you used and for how long. Kept only on this Mac.")
        static let empty = String(localized: "No history yet.")
        static let delete = String(localized: "Delete History…")
        static let keep = String(localized: "Keep history")
        static let oneDay = String(localized: "1 day")
        static let oneWeek = String(localized: "1 week")
        static let oneMonth = String(localized: "1 month")
        static let forever = String(localized: "Forever")
        static let alertTitle = String(localized: "Delete all history?")
        static let alertMessage = String(localized: "Amainar will forget which windows you used and for how long. This can't be undone.")
        static let alertDelete = String(localized: "Delete")
        static let alertCancel = String(localized: "Cancel")
    }

    enum Onboarding {
        static let title = String(localized: "Welcome to Amainar")
        static func intro(shortcut: String) -> String {
            String(localized: "Lost the thread? Press \(shortcut) to see every open window, most recent first.")
        }
        static let introWithoutShortcut = String(localized: "Lost the thread? Click Amainar's icon in the menu bar to see every open window, most recent first.")
        static let options = String(localized: "Options")
        static let done = String(localized: "Done")
    }
}
