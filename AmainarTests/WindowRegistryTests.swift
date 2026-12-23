import ApplicationServices
import CoreGraphics
import Testing
@testable import Amainar

/// AX elements of made-up processes: distinct keys for the registry, never read (the readers are replaced).
@MainActor
struct WindowRegistryTests {
    let frame = CGRect(x: 100, y: 80, width: 1200, height: 800)

    func registry(title: String = "Docs", candidates: [WindowMatcher.Candidate]) -> WindowRegistry {
        WindowRegistry(
            describe: { [frame] _ in (frame, title) },
            screenCaptureCandidates: { _ in candidates }
        )
    }

    @Test func hiddenWindowsStayHiddenUntilTheirAppQuits() {
        let registry = registry(candidates: [])
        let id = registry.id(for: AXUIElementCreateApplication(90_001), pid: 90_001)
        let other = registry.id(for: AXUIElementCreateApplication(90_002), pid: 90_002)
        registry.hide(id)
        #expect(registry.isHidden(id))
        #expect(!registry.isHidden(other))

        registry.forget(pid: 90_001)
        #expect(!registry.isHidden(id))
        #expect(registry.hiddenIDs.isEmpty)
    }

    @Test func hiddenWindowsCanBeShownAgain() {
        let registry = registry(candidates: [])
        let id = registry.id(for: AXUIElementCreateApplication(90_009), pid: 90_009)
        registry.hide(id)
        registry.hide(screenCaptureWindow: 42)
        registry.unhide(id)
        registry.unhide(screenCaptureWindow: 42)
        #expect(!registry.isHidden(id))
        #expect(!registry.isHidden(screenCaptureWindow: 42))
    }

    /// Hidden while only ScreenCaptureKit saw it; then you visit its desktop and Accessibility sees it.
    @Test func windowHiddenOnAnotherDesktopStaysHiddenOnceVisited() {
        let registry = registry(candidates: [.init(windowID: 42, pid: 90_003, title: "Docs", frame: frame, isOnScreen: true)])
        registry.hide(screenCaptureWindow: 42)
        let id = registry.id(for: AXUIElementCreateApplication(90_003), pid: 90_003)
        #expect(registry.isHidden(id))
        #expect(registry.hiddenScreenCaptureWindows.isEmpty) // taken over: no other window can claim it
    }

    /// Listed by ScreenCaptureKit, then visited: the same window, so the same ID, and the same note on its card.
    @Test func windowsKeepTheirIDOnceVisited() {
        let registry = registry(candidates: [.init(windowID: 42, pid: 90_010, title: "Docs", frame: frame, isOnScreen: true)])
        let id = registry.id(forScreenCaptureWindow: 42)
        #expect(registry.id(for: AXUIElementCreateApplication(90_010), pid: 90_010) == id)
        #expect(!registry.isHidden(id))
        #expect(registry.id(forScreenCaptureWindow: 42) != id) // taken over: no other window can claim it
    }

    @Test func otherWindowsDontTakeOverAHiddenOne() {
        // Still on its own desktop (off screen), even with the same frame and title.
        let offScreen = registry(candidates: [.init(windowID: 42, pid: 90_004, title: "Docs", frame: frame, isOnScreen: false)])
        offScreen.hide(screenCaptureWindow: 42)
        #expect(!offScreen.isHidden(offScreen.id(for: AXUIElementCreateApplication(90_004), pid: 90_004)))
        #expect(offScreen.isHidden(screenCaptureWindow: 42))

        // Another app's window.
        let otherApp = registry(candidates: [.init(windowID: 43, pid: 90_005, title: "Docs", frame: frame, isOnScreen: true)])
        otherApp.hide(screenCaptureWindow: 43)
        #expect(!otherApp.isHidden(otherApp.id(for: AXUIElementCreateApplication(90_006), pid: 90_006)))

        // Somewhere else on screen.
        let moved = registry(candidates: [.init(windowID: 44, pid: 90_007, title: "Docs", frame: frame.offsetBy(dx: 300, dy: 0), isOnScreen: true)])
        moved.hide(screenCaptureWindow: 44)
        #expect(!moved.isHidden(moved.id(for: AXUIElementCreateApplication(90_007), pid: 90_007)))
    }

    @Test func nothingIsReadWhenScreenCaptureKitListedNoOtherWindow() {
        var reads = 0
        let registry = WindowRegistry(describe: { _ in reads += 1; return nil }, screenCaptureCandidates: { _ in [] })
        _ = registry.id(for: AXUIElementCreateApplication(90_008), pid: 90_008)
        #expect(reads == 0)
    }

    @Test func closedHiddenScreenCaptureWindowsAreForgotten() {
        let registry = registry(candidates: [])
        registry.hide(screenCaptureWindow: 42)
        registry.hide(screenCaptureWindow: 43)
        registry.retainHiddenScreenCaptureWindows([43, 99])
        #expect(registry.hiddenScreenCaptureWindows == [43])
    }
}
