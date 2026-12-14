import AppKit
import Testing
@testable import Amainar

@MainActor
struct LiveRefreshTests {
    @Test func runsOnlyWhileAWindowIsVisible() async throws {
        let live = LiveRefresh()
        var refreshes = 0
        live.onTick = { refreshes += 1 }
        #expect(!live.isRunning)

        let settings = TestWindows.make()
        let onboarding = TestWindows.make()
        live.windowShown(settings)
        live.windowShown(onboarding)
        #expect(live.isRunning)
        #expect(refreshes == 2) // At once, on each show.

        try await Task.sleep(for: .seconds(LiveRefresh.interval * 1.6))
        #expect(refreshes >= 3)

        settings.close()
        #expect(live.isRunning) // Onboarding is still open.
        onboarding.close()
        #expect(!live.isRunning)

        let stoppedAt = refreshes
        try await Task.sleep(for: .seconds(LiveRefresh.interval * 1.6))
        #expect(refreshes == stoppedAt)

        // Shown again (windows are kept and reused): it starts again.
        Foreground.showUnobtrusively(settings)
        live.windowShown(settings)
        #expect(live.isRunning)
        settings.close()
        #expect(!live.isRunning)
    }
}
