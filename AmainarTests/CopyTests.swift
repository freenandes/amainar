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
}
