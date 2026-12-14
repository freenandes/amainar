import Testing
@testable import Amainar

struct SetupWindowTests {
    @Test func invokedOrReopenedShowsSetupOnlyWithoutAccessibility() {
        #expect(SetupWindow.whenInvoked(hasAccessibility: true, hasCompletedSetup: true) == nil)
        #expect(SetupWindow.whenInvoked(hasAccessibility: true, hasCompletedSetup: false) == nil)
        #expect(SetupWindow.whenInvoked(hasAccessibility: false, hasCompletedSetup: false) == .welcome)
        #expect(SetupWindow.whenInvoked(hasAccessibility: false, hasCompletedSetup: true) == .privacySettings)
    }

    @Test func launchShowsTheWelcomeWindowUntilSetupIsFinished() {
        #expect(SetupWindow.atLaunch(hasAccessibility: true, hasCompletedSetup: false) == .welcome)
        #expect(SetupWindow.atLaunch(hasAccessibility: false, hasCompletedSetup: false) == .welcome)
        #expect(SetupWindow.atLaunch(hasAccessibility: false, hasCompletedSetup: true) == .privacySettings)
        #expect(SetupWindow.atLaunch(hasAccessibility: true, hasCompletedSetup: true) == nil)
    }
}
