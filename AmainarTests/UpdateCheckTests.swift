import Foundation
import Testing
@testable import Amainar

struct ReleaseVersionTests {
    @Test(arguments: [("v0.2.0", "0.1.0"), ("v0.10.0", "0.9.0"), ("v1.0.0", "0.12.3"), ("v0.1.1", "0.1.0")])
    func findsANewerVersion(tag: String, current: String) {
        #expect(ReleaseVersion.newer(tag: tag, than: current) == String(tag.dropFirst()))
    }

    /// The same version, an older one, and tags that aren't a plain version.
    @Test(arguments: ["v0.2.0", "v0.1.9", "", "0.3.0", "v0.3", "v0.3.0-beta", "v0.3.0\nClick here", "v٩.٩.٩", "v99999.0.0"])
    func ignoresAnythingElse(tag: String) {
        #expect(ReleaseVersion.newer(tag: tag, than: "0.2.0") == nil)
    }
}

/// Never reaches GitHub: every check gets a made-up answer.
@MainActor
struct UpdateCheckTests {
    private final class Answers {
        var asked = 0
        var tag: String? = "v0.2.0"
        var isOffline = false

        func next() throws -> String? {
            asked += 1
            if isOffline { throw URLError(.notConnectedToInternet) }
            return tag
        }
    }

    private let answers = Answers()
    private let start = Date(timeIntervalSince1970: 1_000_000_000)

    /// A private defaults domain with the switch as given, so the app's real settings are never touched.
    private func withDefaults(isOn: Bool, _ body: (UserDefaults) async -> Void) async {
        let suite = "dev.amainar.AmainarTests.updates.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        if isOn { defaults.set(true, forKey: "checkForUpdates") }
        await body(defaults)
    }

    private func makeCheck(_ defaults: UserDefaults, currentVersion: String = "0.1.0") -> UpdateCheck {
        UpdateCheck(defaults: defaults, currentVersion: currentVersion) { [answers] in try answers.next() }
    }

    @Test func neverAsksUntilTurnedOn() async {
        await withDefaults(isOn: false) { defaults in
            let check = makeCheck(defaults)
            await check.checkIfDue(now: start)
            #expect(!check.isOn)
            #expect(answers.asked == 0)
            #expect(check.newVersion == nil)
        }
    }

    @Test func asksOnceADay() async {
        await withDefaults(isOn: true) { defaults in
            let check = makeCheck(defaults)
            await check.checkIfDue(now: start)
            await check.checkIfDue(now: start.addingTimeInterval(23 * 60 * 60))
            #expect(answers.asked == 1)
            // Reopening Amainar doesn't ask again, and still knows the new version.
            let reopened = makeCheck(defaults)
            await reopened.checkIfDue(now: start.addingTimeInterval(23 * 60 * 60))
            #expect(answers.asked == 1)
            #expect(reopened.newVersion == "0.2.0")
            await reopened.checkIfDue(now: start.addingTimeInterval(24 * 60 * 60))
            #expect(answers.asked == 2)
        }
    }

    @Test func asksAgainSoonAfterBeingOffline() async {
        await withDefaults(isOn: true) { defaults in
            let check = makeCheck(defaults)
            answers.isOffline = true
            await check.checkIfDue(now: start)
            #expect(check.newVersion == nil)
            answers.isOffline = false
            await check.checkIfDue(now: start.addingTimeInterval(60 * 60))
            #expect(check.newVersion == "0.2.0")
        }
    }

    @Test func anErrorPageCountsAsTheDaysCheckAndKeepsWhatWasKnown() async {
        await withDefaults(isOn: true) { defaults in
            let check = makeCheck(defaults)
            await check.checkIfDue(now: start)
            answers.tag = nil
            await check.checkIfDue(now: start.addingTimeInterval(24 * 60 * 60))
            await check.checkIfDue(now: start.addingTimeInterval(25 * 60 * 60))
            #expect(answers.asked == 2)
            #expect(check.newVersion == "0.2.0")
        }
    }

    @Test func updatingOrTurningItOffClearsTheNotice() async {
        await withDefaults(isOn: true) { defaults in
            let check = makeCheck(defaults)
            await check.checkIfDue(now: start)
            #expect(makeCheck(defaults, currentVersion: "0.2.0").newVersion == nil)
            check.isOn = false
            #expect(check.newVersion == nil)
            #expect(!makeCheck(defaults).isOn)
        }
    }
}
