import Foundation

/// What Pausa never records, captures or shows. Pure, so it's unit-tested.
struct ExclusionList: Equatable, Sendable {
    /// Password managers, excluded out of the box.
    static let defaultBundleIDs: [String] = [
        "com.1password.1password",      // 1Password 8
        "com.agilebits.onepassword7",   // 1Password 7
        "com.bitwarden.desktop",        // Bitwarden
        "com.apple.keychainaccess",     // Keychain Access
        "com.apple.Passwords",          // Passwords
    ]

    /// Browsers whose private windows are detected by title.
    static let browserBundleIDs: Set<String> = [
        "com.apple.safari", "com.apple.safaritechnologypreview",
        "com.google.chrome", "com.google.chrome.beta", "com.google.chrome.canary", "org.chromium.chromium",
        "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly",
        "com.microsoft.edgemac", "com.microsoft.edgemac.beta", "com.microsoft.edgemac.dev",
        "com.brave.browser", "company.thebrowser.browser", "com.vivaldi.vivaldi", "com.operasoftware.opera",
    ]

    /// Title markers browsers add to private windows. Matching errs on the side of hiding.
    static let privateWindowMarkers = ["private browsing", "incognito", "inprivate", "(private)"]

    var bundleIDs: [String]
    /// Pausa itself: always excluded, can't be removed.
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

    static func isBrowser(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return browserBundleIDs.contains(bundleID.lowercased())
    }

    static func isPrivateWindow(bundleID: String?, title: String?) -> Bool {
        guard let bundleID = bundleID?.lowercased(), browserBundleIDs.contains(bundleID),
              let title = title?.lowercased(), !title.isEmpty else { return false }
        return privateWindowMarkers.contains { title.contains($0) }
    }

    /// `windowTitle` is nil when deciding about a whole app.
    func shouldIgnore(bundleID: String?, windowTitle: String?) -> Bool {
        isExcluded(bundleID: bundleID) || Self.isPrivateWindow(bundleID: bundleID, title: windowTitle)
    }

    mutating func add(_ bundleID: String) {
        guard !bundleID.isEmpty, !isExcluded(bundleID: bundleID) else { return }
        bundleIDs.append(bundleID)
    }

    mutating func remove(_ bundleID: String) {
        bundleIDs.removeAll { $0.lowercased() == bundleID.lowercased() }
    }
}
