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

    /// Every window of these is private, and their titles don't say so.
    @Test func alwaysPrivateBrowsersExcludedByDefault() {
        let list = ExclusionList(ownBundleID: own)
        #expect(list.isExcluded(bundleID: "org.torproject.torbrowser"))
        #expect(list.isExcluded(bundleID: "net.mullvad.mullvadbrowser"))
        for id in ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox"] {
            #expect(!list.isExcluded(bundleID: id), "\(id) should show its windows")
        }
    }
}
