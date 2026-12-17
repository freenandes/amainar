import Foundation
import Observation

/// User settings persisted in UserDefaults.
@Observable
@MainActor
final class SettingsStore {
    private static let exclusionsKey = "excludedBundleIDs"
    private static let onboardingKey = "hasCompletedOnboarding"
    private static let thumbnailsKey = "showThumbnails"
    private static let windowOrderKey = "windowOrder"
    private static let inFocusFirstKey = "inFocusFirst"
    private static let retentionKey = "historyRetention"
    private static let settingsPaneKey = "settingsPane"
    private static let privateWindowsKey = "excludePrivateWindows"
    private static let formerDefaultsRemovedKey = "removedFormerDefaultExclusions"

    @ObservationIgnored private let defaults: UserDefaults
    private(set) var exclusions: ExclusionList

    /// "Incognito windows" is in the Never Recorded list (`PrivateWindows`).
    var excludesPrivateWindows: Bool {
        didSet { defaults.set(excludesPrivateWindows, forKey: Self.privateWindowsKey) }
    }

    /// Off: Amainar never captures the screen (no recording indicator), cards show the app icon.
    var showThumbnails: Bool {
        didSet { defaults.set(showThumbnails, forKey: Self.thumbnailsKey) }
    }

    /// How the view orders its cards, as last chosen there.
    var windowOrder: WindowOrder {
        didSet { defaults.set(windowOrder.rawValue, forKey: Self.windowOrderKey) }
    }

    /// The windows in focus (the last one you were in on each desktop) get the first cards, whatever the order.
    var inFocusFirst: Bool {
        didSet { defaults.set(inFocusFirst, forKey: Self.inFocusFirstKey) }
    }

    /// How long focus history is kept.
    var historyRetention: HistoryRetention {
        didSet {
            defaults.set(historyRetention.rawValue, forKey: Self.retentionKey)
            if historyRetention != oldValue { onHistoryRetentionChange?(historyRetention) }
        }
    }

    /// The Settings pane last shown, where Settings reopens.
    var settingsPane: SettingsPane {
        didSet { defaults.set(settingsPane.rawValue, forKey: Self.settingsPaneKey) }
    }

    /// Called when the retention period changes, to apply it right away.
    @ObservationIgnored var onHistoryRetentionChange: ((HistoryRetention) -> Void)?

    /// Called with a bundle ID right after it's excluded, to purge its history.
    @ObservationIgnored var onExcluded: ((String) -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.stringArray(forKey: Self.exclusionsKey)
        exclusions = ExclusionList(bundleIDs: stored ?? ExclusionList.defaultBundleIDs)
        excludesPrivateWindows = defaults.object(forKey: Self.privateWindowsKey) as? Bool ?? true
        showThumbnails = defaults.object(forKey: Self.thumbnailsKey) as? Bool ?? true
        windowOrder = defaults.string(forKey: Self.windowOrderKey).flatMap(WindowOrder.init(rawValue:)) ?? .default
        inFocusFirst = defaults.bool(forKey: Self.inFocusFirstKey)
        historyRetention = defaults.string(forKey: Self.retentionKey).flatMap(HistoryRetention.init(rawValue:)) ?? .default
        settingsPane = defaults.string(forKey: Self.settingsPaneKey).flatMap(SettingsPane.init(rawValue:)) ?? .general

        if !defaults.bool(forKey: Self.formerDefaultsRemovedKey) {
            defaults.set(true, forKey: Self.formerDefaultsRemovedKey)
            if stored != nil {
                ExclusionList.formerDefaultBundleIDs.forEach { exclusions.remove($0) }
                save()
            }
        }
    }

    var hasCompletedOnboarding: Bool {
        get { defaults.bool(forKey: Self.onboardingKey) }
        set { defaults.set(newValue, forKey: Self.onboardingKey) }
    }

    func exclude(_ bundleID: String) {
        guard !exclusions.isExcluded(bundleID: bundleID) else { return }
        exclusions.add(bundleID)
        save()
        onExcluded?(bundleID)
    }

    func include(_ bundleID: String) {
        exclusions.remove(bundleID)
        save()
    }

    /// Puts back the default exclusions you removed. Apps you added stay excluded: dropping them here would
    /// quietly start recording apps you chose to keep private.
    func restoreDefaults() {
        if !excludesPrivateWindows { excludesPrivateWindows = true }
        let missing = ExclusionList.defaultBundleIDs.filter { !exclusions.isExcluded(bundleID: $0) }
        guard !missing.isEmpty else { return }
        missing.forEach { exclusions.add($0) }
        save()
        missing.forEach { onExcluded?($0) }
    }

    private func save() {
        defaults.set(exclusions.bundleIDs, forKey: Self.exclusionsKey)
    }
}
