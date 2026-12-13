import Foundation
import Testing
@testable import Pausa

@MainActor
struct SettingsStoreTests {
    /// A private defaults domain, so the app's real settings are never touched.
    private func withDefaults(_ body: (UserDefaults) -> Void) {
        let suite = "dev.pausa.PausaTests.settings.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        body(defaults)
    }

    @Test func restoreDefaultsKeepsAppsYouAdded() {
        withDefaults { defaults in
            let store = SettingsStore(defaults: defaults)
            store.exclude("com.example.bank")
            store.include("com.bitwarden.desktop")
            var purged: [String] = []
            store.onExcluded = { purged.append($0) }

            store.restoreDefaults()

            #expect(store.exclusions.isExcluded(bundleID: "com.example.bank"))
            #expect(store.exclusions.isExcluded(bundleID: "com.bitwarden.desktop"))
            #expect(purged == ["com.bitwarden.desktop"])
            #expect(SettingsStore(defaults: defaults).exclusions.isExcluded(bundleID: "com.example.bank"))
        }
    }

    @Test func restoreDefaultsWithNothingMissingChangesNothing() {
        withDefaults { defaults in
            let store = SettingsStore(defaults: defaults)
            let before = store.exclusions.bundleIDs
            var purged: [String] = []
            store.onExcluded = { purged.append($0) }

            store.restoreDefaults()

            #expect(store.exclusions.bundleIDs == before)
            #expect(purged.isEmpty)
        }
    }

    @Test func excludeAndIncludePersist() {
        withDefaults { defaults in
            let store = SettingsStore(defaults: defaults)
            var purged: [String] = []
            store.onExcluded = { purged.append($0) }

            store.exclude("com.example.chat")
            store.exclude("com.example.chat")
            #expect(purged == ["com.example.chat"])
            #expect(SettingsStore(defaults: defaults).exclusions.isExcluded(bundleID: "com.example.chat"))

            store.include("com.example.chat")
            #expect(!SettingsStore(defaults: defaults).exclusions.isExcluded(bundleID: "com.example.chat"))
        }
    }

    @Test func windowOrderAndInFocusFirstPersist() {
        withDefaults { defaults in
            let store = SettingsStore(defaults: defaults)
            #expect(store.windowOrder == .recentlyOpened)
            #expect(!store.inFocusFirst)

            store.windowOrder = .firstOpened
            store.inFocusFirst = true
            let reloaded = SettingsStore(defaults: defaults)
            #expect(reloaded.windowOrder == .firstOpened)
            #expect(reloaded.inFocusFirst)
        }
    }

    @Test func unknownStoredOrderFallsBackToDefault() {
        withDefaults { defaults in
            defaults.set("byColor", forKey: "windowOrder")
            #expect(SettingsStore(defaults: defaults).windowOrder == .default)
        }
    }
}
