import Testing
@testable import Pausa

struct ExclusionListTests {
    let own = "dev.pausa.Pausa"

    @Test func passwordManagersExcludedByDefault() {
        let list = ExclusionList(ownBundleID: own)
        for id in ["com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop",
                   "com.apple.keychainaccess", "com.apple.Passwords"] {
            #expect(list.isExcluded(bundleID: id), "\(id) should be excluded")
        }
        #expect(!list.isExcluded(bundleID: "com.apple.Safari"))
    }

    @Test func ownAppAlwaysExcludedEvenWithEmptyList() {
        let list = ExclusionList(bundleIDs: [], ownBundleID: own)
        #expect(list.isExcluded(bundleID: own))
    }

    @Test func matchingIsCaseInsensitive() {
        let list = ExclusionList(bundleIDs: ["com.Example.App"], ownBundleID: own)
        #expect(list.isExcluded(bundleID: "com.example.app"))
    }

    @Test func nilOrEmptyBundleIDIsNotExcluded() {
        let list = ExclusionList(ownBundleID: own)
        #expect(!list.isExcluded(bundleID: nil))
        #expect(!list.isExcluded(bundleID: ""))
    }

    @Test func addAndRemove() {
        var list = ExclusionList(bundleIDs: [], ownBundleID: own)
        list.add("com.example.app")
        list.add("com.example.app")
        #expect(list.bundleIDs == ["com.example.app"])
        list.remove("COM.EXAMPLE.APP")
        #expect(list.bundleIDs.isEmpty)
    }

    @Test(arguments: [
        ("org.mozilla.firefox", "Inbox — Private Browsing", true),
        ("com.google.Chrome", "New Tab - Google Chrome (Incognito)", true),
        ("com.microsoft.edgemac", "New InPrivate tab - Microsoft Edge", true),
        ("com.brave.Browser", "Search (Private)", true),
        ("com.apple.Safari", "Apple", false),
        ("com.google.Chrome", "Pricing page", false),
        // Markers only count in browsers.
        ("com.apple.TextEdit", "Incognito notes.txt", false),
    ])
    func privateWindowDetection(bundleID: String, title: String, expected: Bool) {
        #expect(ExclusionList.isPrivateWindow(bundleID: bundleID, title: title) == expected)
    }

    @Test func recognizesBrowsers() {
        #expect(ExclusionList.isBrowser("com.google.Chrome"))
        #expect(ExclusionList.isBrowser("com.apple.Safari"))
        #expect(!ExclusionList.isBrowser("com.apple.TextEdit"))
        #expect(!ExclusionList.isBrowser(nil))
    }

    @Test func shouldIgnoreCombinesAppAndWindowRules() {
        let list = ExclusionList(ownBundleID: own)
        #expect(list.shouldIgnore(bundleID: "com.bitwarden.desktop", windowTitle: nil))
        #expect(list.shouldIgnore(bundleID: "org.mozilla.firefox", windowTitle: "x — Private Browsing"))
        #expect(!list.shouldIgnore(bundleID: "org.mozilla.firefox", windowTitle: nil))
        #expect(!list.shouldIgnore(bundleID: "org.mozilla.firefox", windowTitle: "Docs"))
    }
}
