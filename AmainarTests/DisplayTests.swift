import CoreGraphics
import Testing
@testable import Amainar

struct DisplayTests {
    /// A laptop with a monitor on its left and another above it, as `NSScreen` lists them: from the bottom left.
    static let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)
    static let left = CGRect(x: -2560, y: 0, width: 2560, height: 1440)
    static let above = CGRect(x: 0, y: 982, width: 1920, height: 1080)

    /// Windows' frames count from the top left.
    static let onLaptop = CGRect(x: 84, y: 150, width: 1344, height: 717)
    static let onLeft = CGRect(x: -2560, y: -428, width: 2560, height: 1410)
    static let onAbove = CGRect(x: 100, y: -1000, width: 800, height: 600)

    private func displays(showing window: CGRect, among screens: [CGRect]) -> [Int] {
        Display.all(screens).filter { $0.shows(window) }.map(\.index)
    }

    @Test func aWindowIsOnTheDisplayItsCenterIsOn() {
        let screens = [Self.laptop, Self.left, Self.above]
        #expect(displays(showing: Self.onLaptop, among: screens) == [0])
        #expect(displays(showing: Self.onLeft, among: screens) == [1])
        #expect(displays(showing: Self.onAbove, among: screens) == [2])
        #expect(displays(showing: CGRect(x: -300, y: 100, width: 1000, height: 600), among: screens) == [0]) // on two, mostly here
    }

    /// Unplugging a monitor, or a window dragged out of sight, never loses a card.
    @Test func aWindowOutOfSightIsOnTheClosestDisplay() {
        #expect(displays(showing: Self.onLeft, among: [Self.laptop]) == [0])
        #expect(displays(showing: CGRect(x: -9000, y: 0, width: 400, height: 300), among: [Self.laptop, Self.left]) == [1])
        #expect(displays(showing: CGRect(x: 1600, y: 5000, width: 400, height: 300), among: [Self.laptop, Self.left]) == [0])
        #expect(displays(showing: .zero, among: [Self.left]) == [0])
    }

    @Test func noWindowIsOnTwoDisplaysOrNone() {
        for screens in [[Self.laptop], [Self.laptop, Self.left], [Self.left, Self.laptop, Self.above], [Self.laptop, Self.laptop]] {
            for x in stride(from: -4000, through: 4000, by: 250) {
                for y in stride(from: -3000, through: 3000, by: 250) {
                    let window = CGRect(x: x, y: y, width: 500, height: 500)
                    #expect(displays(showing: window, among: screens).count == 1, "\(window) among \(screens)")
                }
            }
        }
    }
}
