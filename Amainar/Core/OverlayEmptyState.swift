/// Why the view of open windows has no cards.
///
/// Windows are listed through Accessibility. Screen Recording adds the ones on desktops not visited since Amainar
/// started, so without it Amainar can't tell there are no windows, only that it found none.
/// Minimized windows and windows on other desktops (full screen ones too) are shown as cards, so there's no state
/// for "only windows Amainar doesn't show".
enum OverlayEmptyState: Equatable {
    case missingPermission(Permissions.Pane, needsReopen: Bool)
    case allHidden(count: Int)
    case nothingOpen

    static func reason(hasAccessibility: Bool, screenRecording: PermissionState, hiddenCount: Int) -> Self {
        if !hasAccessibility { return .missingPermission(.accessibility, needsReopen: false) }
        // Hidden windows show Amainar can see them: then Screen Recording is the optional extra it is.
        if screenRecording != .allowed, hiddenCount == 0 {
            return .missingPermission(.screenRecording, needsReopen: screenRecording == .needsReopen)
        }
        return hiddenCount > 0 ? .allHidden(count: hiddenCount) : .nothingOpen
    }
}
