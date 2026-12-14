import Foundation

/// The apps Amainar never records, captures or shows. Pure, so it's unit-tested.
///
/// Private browser windows aren't recognized: matching their titles proved too fragile (each browser words
/// them differently in each language, and some say nothing). Each card can hide its window or exclude its app.
struct ExclusionList: Equatable, Sendable {
    /// Excluded out of the box: only apps that ship with macOS and show secrets. Third-party apps (password
    /// managers, private browsers) are yours to add: Amainar doesn't guess which ones you use.
    static let defaultBundleIDs: [String] = [
        "com.apple.keychainaccess",     // Keychain Access
        "com.apple.Passwords",          // Passwords
    ]

    /// Third-party apps that earlier versions excluded by default. Removed once from a stored list, since nobody
    /// chose them; added again by hand, they stay.
    static let formerDefaultBundleIDs: [String] = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "org.torproject.torbrowser",
        "net.mullvad.mullvadbrowser",
    ]

    var bundleIDs: [String]
    /// Amainar itself: always excluded, can't be removed.
    var ownBundleID: String?

    init(bundleIDs: [String] = ExclusionList.defaultBundleIDs, ownBundleID: String? = Bundle.main.bundleIdentifier) {
        self.bundleIDs = bundleIDs
        self.ownBundleID = ownBundleID
    }

    func isExcluded(bundleID: String?) -> Bool {
        guard let bundleID = bundleID?.lowercased(), !bundleID.isEmpty else { return false }
        if bundleID == ownBundleID?.lowercased() { return true }
        return bundleIDs.contains { $0.lowercased() == bundleID }
    }

    mutating func add(_ bundleID: String) {
        guard !bundleID.isEmpty, !isExcluded(bundleID: bundleID) else { return }
        bundleIDs.append(bundleID)
    }

    mutating func remove(_ bundleID: String) {
        bundleIDs.removeAll { $0.lowercased() == bundleID.lowercased() }
    }
}
