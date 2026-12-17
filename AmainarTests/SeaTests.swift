import AppKit
import SwiftUI
import Testing
@testable import Amainar

struct SeaTests {
    @Test(arguments: [
        (false, false, true), (true, false, false), (false, true, false), (true, true, false),
    ])
    func animatesOnlyWhenNothingAsksForStillness(reduceMotion: Bool, lowPowerMode: Bool, expected: Bool) {
        #expect(SeaMotion.animates(reduceMotion: reduceMotion, lowPowerMode: lowPowerMode) == expected)
    }

    /// Never a black or empty background, in either appearance.
    @MainActor @Test func seaIsOpaqueBlueWater() throws {
        let image = try #require(ImageRenderer(content: SeaBackground().frame(width: 400, height: 250)).cgImage)
        let color = try #require(NSBitmapImageRep(cgImage: image).colorAt(x: image.width / 2, y: image.height / 2)?.usingColorSpace(.sRGB))
        #expect(color.alphaComponent == 1)
        #expect(color.blueComponent > color.redComponent + 0.1)
    }
}
