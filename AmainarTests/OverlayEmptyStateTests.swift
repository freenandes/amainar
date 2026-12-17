import Testing
@testable import Amainar

struct OverlayEmptyStateTests {
    @Test func missingAccessibilityComesFirst() {
        for screenRecording in [PermissionState.allowed, .missing, .needsReopen] {
            for hiddenCount in [0, 3] {
                #expect(OverlayEmptyState.reason(hasAccessibility: false, screenRecording: screenRecording, hiddenCount: hiddenCount)
                    == .missingPermission(.accessibility, needsReopen: false))
            }
        }
    }

    @Test func missingScreenRecordingIsNeverReadAsNothingOpen() {
        #expect(OverlayEmptyState.reason(hasAccessibility: true, screenRecording: .missing, hiddenCount: 0)
            == .missingPermission(.screenRecording, needsReopen: false))
        #expect(OverlayEmptyState.reason(hasAccessibility: true, screenRecording: .needsReopen, hiddenCount: 0)
            == .missingPermission(.screenRecording, needsReopen: true))
    }

    @Test func hiddenWindowsShowAmainarCanSeeThem() {
        #expect(OverlayEmptyState.reason(hasAccessibility: true, screenRecording: .allowed, hiddenCount: 2) == .allHidden(count: 2))
        #expect(OverlayEmptyState.reason(hasAccessibility: true, screenRecording: .missing, hiddenCount: 1) == .allHidden(count: 1))
    }

    @Test func nothingOpenOnlyWithBothPermissions() {
        #expect(OverlayEmptyState.reason(hasAccessibility: true, screenRecording: .allowed, hiddenCount: 0) == .nothingOpen)
    }
}
