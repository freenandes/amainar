import Foundation
import Observation

/// User settings persisted in UserDefaults.
@Observable
@MainActor
final class SettingsStore {
    private static let exclusionsKey = "excludedBundleIDs"
    private static let onboardingKey = "hasCompletedOnboarding"
    private static let thumbnailsKey = "showThumbnails"

    @ObservationIgnored private let defaults: UserDefaults
    private(set) var exclusions: ExclusionList

    /// Off: Pausa never captures the screen (no recording indicator), cards show the app icon.
    var showThumbnails: Bool {
        didSet { defaults.set(showThumbnails, forKey: Self.thumbnailsKey) }
    }

    /// Called with a bundle ID right after it's excluded, to purge its history.
    @ObservationIgnored var onExcluded: ((String) -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.stringArray(forKey: Self.exclusionsKey)
        exclusions = ExclusionList(bundleIDs: stored ?? ExclusionList.defaultBundleIDs)
        showThumbnails = defaults.object(forKey: Self.thumbnailsKey) as? Bool ?? true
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
