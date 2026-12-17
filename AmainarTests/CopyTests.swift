import Testing
@testable import Amainar

struct CopyTests {
    /// The error points to the pane by the name the Mac shows.
    @Test(arguments: [
        (14, "Couldn't change this. Try again in System Settings › General › Login Items."),
        (15, "Couldn't change this. Try again in System Settings › General › Login Items & Extensions."),
        (26, "Couldn't change this. Try again in System Settings › General › Login Items & Extensions."),
    ])
    func loginItemErrorNamesThePaneByVersion(version: Int, expected: String) {
        #expect(Copy.General.loginItemError(macOSMajorVersion: version) == expected)
    }

    @Test func hiddenWindowsUseTheSingularForOne() {
        #expect(Copy.Overlay.allHidden(1) == "You've hidden your only window from this view.")
        #expect(Copy.Overlay.allHidden(4) == "You've hidden all 4 windows from this view.")
        #expect(Copy.Overlay.pickFromHidden(1) == "or pick it from “1 hidden window” above")
        #expect(Copy.Overlay.pickFromHidden(4) == "or pick some from “4 hidden windows” above")
    }
}
