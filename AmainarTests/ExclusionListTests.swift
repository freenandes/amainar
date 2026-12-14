import Testing
@testable import Amainar

struct ExclusionListTests {
    let own = "dev.amainar.Amainar"

    /// Only apps that ship with macOS: third-party apps are the user's to add, never guessed.
    @Test func onlyMacOSAppsExcludedByDefault() {
        let list = ExclusionList(ownBundleID: own)
        #expect(list.bundleIDs == ["com.apple.keychainaccess", "com.apple.Passwords"])
        for id in ["com.bitwarden.desktop", "com.1password.1password", "org.torproject.torbrowser", "com.apple.Safari"] {
            #expect(!list.isExcluded(bundleID: id), "\(id) should be the user's choice")
        }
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
}
