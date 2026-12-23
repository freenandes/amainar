// swiftlint:disable file_length
// Every user-facing string lives here, so this list of constants grows with the app.
import Foundation

/// All of Amainar's user-facing copy, as `String(localized:)` so the build fills in Localizable.xcstrings.
/// Info.plist strings stay in project.yml: macOS reads them from the bundle.
enum Copy {
    /// "like ⌃⌥⌘": the modifiers Amainar recommends, also its default shortcut's.
    static let recommendedModifiers = "⌃⌥⌘"
    static let nothingLeaves = String(localized: "Your windows and history stay on this Mac.")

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
        static func shortcutBlocked(by app: String) -> String { String(localized: "Shortcut may be blocked by \(app)…") }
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
        /// Spelled-out modifiers and keys: "Control-Option-Command-Space".
        static let control = String(localized: "Control")
        static let option = String(localized: "Option")
        static let shift = String(localized: "Shift")
        static let command = String(localized: "Command")
        static let space = String(localized: "Space")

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
        static let footer = String(localized: "Amainar never records, captures or shows these apps and windows. Adding an app also deletes its history and notes.")
        static let incognitoWindows = String(localized: "Incognito windows in Chromium browsers")
        static let incognitoWindowsHelp = String(localized: "Windows that Chrome, Edge, Brave or another Chromium browser says are incognito. Amainar asks each browser once you allow it in Automation settings. Safari and Firefox don't say: add them as apps to leave all their windows out.")
        static let restoreDefaults = String(localized: "Restore Defaults")
        static let add = String(localized: "Add an app")
        static let remove = String(localized: "Remove the selected app")
        static let openApps = String(localized: "Open Apps")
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
        static let alertMessage = String(localized: "Amainar will forget which windows you used and for how long. Your notes stay. This can't be undone.")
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

/// The view of open windows, its cards and the app's other menus and alerts.
extension Copy {
    /// Apple's standard menu items: Amainar's own main menu, and the app shortcuts it won't take ("⌘P is Print
    /// in most apps"). Its Quit item is `MenuBar.quit`.
    enum MenuItems {
        static let edit = String(localized: "Edit")
        static let window = String(localized: "Window")
        static let selectAll = String(localized: "Select All")
        static let bold = String(localized: "Bold")
        static let copy = String(localized: "Copy")
        static let useSelectionForFind = String(localized: "Use Selection for Find")
        static let find = String(localized: "Find")
        static let findNext = String(localized: "Find Next")
        static let findPrevious = String(localized: "Find Previous")
        static let hide = String(localized: "Hide")
        static let hideOthers = String(localized: "Hide Others")
        static let italic = String(localized: "Italic")
        static let jumpToSelection = String(localized: "Jump to Selection")
        static let minimize = String(localized: "Minimize")
        static let minimizeAll = String(localized: "Minimize All")
        static let new = String(localized: "New")
        static let newFolder = String(localized: "New Folder")
        static let open = String(localized: "Open")
        static let print = String(localized: "Print")
        static let pageSetup = String(localized: "Page Setup")
        static let quit = String(localized: "Quit")
        static let reload = String(localized: "Reload")
        static let save = String(localized: "Save")
        static let duplicate = String(localized: "Duplicate")
        static let saveAs = String(localized: "Save As")
        static let newTab = String(localized: "New Tab")
        static let underline = String(localized: "Underline")
        static let paste = String(localized: "Paste")
        static let pasteAndMatchStyle = String(localized: "Paste and Match Style")
        static let close = String(localized: "Close")
        static let closeAll = String(localized: "Close All")
        static let cut = String(localized: "Cut")
        static let undo = String(localized: "Undo")
        static let redo = String(localized: "Redo")
        static let settings = String(localized: "Settings")
        static let cancel = String(localized: "Cancel")
        static let help = String(localized: "Help")
        static let back = String(localized: "Back")
        static let forward = String(localized: "Forward")
        static let zoomIn = String(localized: "Zoom In")
        static let zoomOut = String(localized: "Zoom Out")
        static let actualSize = String(localized: "Actual Size")
        static let fullScreen = String(localized: "Full Screen")
        static let emojiAndSymbols = String(localized: "Emoji & Symbols")
    }

    /// What macOS uses its own shortcuts for: completes "<keys> is used by macOS for …". Lowercase, except names.
    enum SystemShortcuts {
        static let switchingApps = String(localized: "switching apps")
        static let switchingWindows = String(localized: "switching windows")
        static let spotlight = String(localized: "Spotlight")
        static let searchingInFinder = String(localized: "searching in Finder")
        static let forceQuittingApps = String(localized: "force quitting apps")
        static let lockingTheScreen = String(localized: "locking the screen")
        static let loggingOut = String(localized: "logging out")
        static let showingOrHidingTheDock = String(localized: "showing or hiding the Dock")
        static let screenshots = String(localized: "screenshots")
        static let missionControl = String(localized: "Mission Control")
        static let appExpose = String(localized: "App Exposé")
        static let movingBetweenSpaces = String(localized: "moving between spaces")
    }

    enum Updates {
        static let title = String(localized: "Check for updates")
        static let caption = String(localized: "Once a day, Amainar asks GitHub for the latest version number. Nothing about your windows or history is sent.")
        static func menuItem(_ version: String) -> String { String(localized: "Version \(version) Available…") }
        static func tooltip(_ version: String) -> String { String(localized: "Amainar \(version) is available — right-click to get it") }
        /// What VoiceOver says for the menu bar icon.
        static let iconName = String(localized: "Amainar, new version available")
    }

    enum SecureInput {
        static let title = String(localized: "Secure keyboard input is on")
        static let ok = String(localized: "OK")
        static let anotherApp = String(localized: "another app")
        static let heldByLoginWindow = String(localized: "macOS left secure keyboard input on after the screen was locked, which can stop global shortcuts like Amainar's from working. Lock your Mac (⌃⌘Q) and unlock it to clear it. Until then, click the menu bar icon.")
        static func heldBy(_ app: String) -> String {
            String(localized: "\(app) has secure keyboard input on (a focused password field, or a setting like Terminal's Secure Keyboard Entry), which can stop global shortcuts from working. Until it's off, click the menu bar icon.")
        }
    }

    /// The view of open windows.
    enum Overlay {
        static let title = String(localized: "Take a moment. Breathe.")
        static func closeHint(_ shortcut: String) -> String { String(localized: "\(shortcut) or Esc to close") }
        static let escToClose = String(localized: "Esc to close")
        static let settings = String(localized: "Settings")
        static let settingsHelp = String(localized: "Amainar Settings (⌘,)")
        static let sort = String(localized: "Sort:")
        static let sortHelp = String(localized: "How the windows are sorted")
        static let oneWindow = String(localized: "1 window you were working in.")
        static func windows(_ count: Int) -> String { String(localized: "\(count) windows you were working in.") }
        static let lastUsed = String(localized: "Last used")
        static let mostTimeSpent = String(localized: "Most time spent")
        static let orderOpened = String(localized: "Order opened")
        // Empty states.
        static let cantSeeWindows = String(localized: "Amainar can't see your windows.")
        static let needsAccessibility = String(localized: "It needs Accessibility permission to show them here.")
        static let needsScreenRecording = String(localized: "It needs Screen Recording permission to show them here.")
        static func allHidden(_ count: Int) -> String {
            count == 1
                ? String(localized: "You've hidden your only window from this view.")
                : String(localized: "You've hidden all \(count) windows from this view.")
        }
        static let showAllHidden = String(localized: "Show all")
        static func pickFromHidden(_ count: Int) -> String {
            count == 1
                ? String(localized: "or pick it from “\(hidden(count))” above")
                : String(localized: "or pick some from “\(hidden(count))” above")
        }
        static let nothingOpen = String(localized: "Nothing open. A clean slate.")
        static let nothingOpenDetail = String(localized: "Open something and it'll show up here next time you pause.")
        static func hidden(_ count: Int) -> String {
            count == 1 ? String(localized: "1 hidden window") : String(localized: "\(count) hidden windows")
        }
        static let showAll = String(localized: "Show All")
        static let hiddenHelp = String(localized: "Windows you hid. Choose one to show it again.")
        static let openSetup = String(localized: "Open Setup")
        static let thumbnailsOff = String(localized: "Thumbnails are off. Allow Screen Recording to see a preview of each window.")
    }

    enum Card {
        static let hide = String(localized: "Hide This Window")
        static func alwaysExclude(_ app: String) -> String { String(localized: "Always Exclude \(app)") }
        static func actionsHelp(_ app: String) -> String { String(localized: "Add a note, hide this window or exclude \(app)") }
        static let inFocus = String(localized: "In focus")
        static func seconds(_ seconds: Int) -> String { String(localized: "\(seconds) s") }
        static func minutes(_ minutes: Int) -> String { String(localized: "\(minutes) min") }
        static func hours(_ hours: Int) -> String { String(localized: "\(hours) h") }
        static func hoursAndMinutes(_ hours: Int, _ minutes: Int) -> String { String(localized: "\(hours) h \(minutes) min") }
        static func focus(_ duration: String) -> String { String(localized: "\(duration) of focus") }
        static let notFocused = String(localized: "Not focused since Amainar started")
        static let untitled = String(localized: "Untitled window")
        static let minimized = String(localized: "Minimized")
        static let onThisDesktop = String(localized: "On this desktop")
        static let addNote = String(localized: "Add Note")
        static let editNote = String(localized: "Edit Note")
        static let notePrompt = String(localized: "Where did you leave off?")
        static let more = String(localized: "More")
        static func charactersLeft(_ count: Int) -> String { String(localized: "\(count) left") }
    }
}
