import CoreGraphics
import Testing
@testable import Amainar

struct PrivateWindowMatchTests {
    let left = CGRect(x: 0, y: 25, width: 800, height: 600)
    let full = CGRect(x: 0, y: 25, width: 1440, height: 875)

    @Test func frameTellsWindowsApart() {
        let windows = [PrivateWindowMatch.Window(title: "A", frame: left, isPrivate: true),
                       PrivateWindowMatch.Window(title: "B", frame: full, isPrivate: false)]
        #expect(PrivateWindowMatch.isPrivate(title: "renamed", frame: left, among: windows) == true)
        #expect(PrivateWindowMatch.isPrivate(title: "renamed", frame: full, among: windows) == false)
    }

    @Test func titleTellsApartWindowsWithTheSameFrame() {
        let windows = [PrivateWindowMatch.Window(title: "A", frame: full, isPrivate: true),
                       PrivateWindowMatch.Window(title: "B", frame: full, isPrivate: false)]
        #expect(PrivateWindowMatch.isPrivate(title: "A", frame: full, among: windows) == true)
        #expect(PrivateWindowMatch.isPrivate(title: "B", frame: full, among: windows) == false)
    }

    /// Unsure is nil, which Amainar treats as private until the browser answers again.
    @Test func unsureWhenNothingOrBothMatch() {
        let windows = [PrivateWindowMatch.Window(title: "A", frame: full, isPrivate: true),
                       PrivateWindowMatch.Window(title: "A", frame: full, isPrivate: false)]
        #expect(PrivateWindowMatch.isPrivate(title: "A", frame: full, among: windows) == nil)
        #expect(PrivateWindowMatch.isPrivate(title: "C", frame: full, among: windows) == nil)
        #expect(PrivateWindowMatch.isPrivate(title: "A", frame: left, among: windows) == nil)
    }
}
