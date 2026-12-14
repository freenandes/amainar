/// Where Amainar sends you to set it up: the welcome window until setup is finished once, then Settings on the
/// Privacy pane, whose first section is the permissions.
enum SetupWindow: Equatable {
    case welcome
    case privacySettings

    /// Amainar was opened again (Finder, Spotlight, `open`) or its shortcut or menu bar icon used: a setup window
    /// only when Accessibility is missing, since without it Amainar has nothing to show.
    static func whenInvoked(hasAccessibility: Bool, hasCompletedSetup: Bool) -> SetupWindow? {
        guard !hasAccessibility else { return nil }
        return hasCompletedSetup ? .privacySettings : .welcome
    }

    /// At launch: the welcome window until setup is finished, then only when Accessibility is missing.
    static func atLaunch(hasAccessibility: Bool, hasCompletedSetup: Bool) -> SetupWindow? {
        guard hasCompletedSetup else { return .welcome }
        return whenInvoked(hasAccessibility: hasAccessibility, hasCompletedSetup: true)
    }
}
