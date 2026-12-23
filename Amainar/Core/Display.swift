import CoreGraphics

/// One of the displays the view covers, with the cards of its own windows. `Display()` is the only one: it has them all.
struct Display: Equatable {
    var index = 0
    /// Every display's frame, in the coordinates of windows' frames: from the top left of the main display.
    var frames = [CGRect.zero]

    /// - Parameter screens: the frames of `NSScreen.screens`, from the bottom left of the main display, the first one.
    static func all(_ screens: [CGRect]) -> [Display] {
        let frames = screens.map { $0.offsetBy(dx: 0, dy: screens[0].height - $0.minY - $0.maxY) }
        return frames.indices.map { Display(index: $0, frames: frames) }
    }

    /// A window is on one display, never none or two: the one its center is on or, out of sight, the closest.
    func shows(_ window: CGRect) -> Bool {
        let distances = frames.map { hypot(max($0.minX - window.midX, 0, window.midX - $0.maxX), max($0.minY - window.midY, 0, window.midY - $0.maxY)) }
        return distances.firstIndex(of: distances.min() ?? 0) == index
    }
}
