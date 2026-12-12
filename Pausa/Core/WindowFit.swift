import CoreGraphics

/// Keeps a window inside the usable part of its screen (below the menu bar, beside the Dock).
enum WindowFit {
    /// The frame for a window that would like to be `preferredHeight` tall: never taller than `visible`,
    /// at least `minimumHeight` when there's room, top edge kept where it was, and moved fully on screen.
    static func frame(for current: CGRect, preferredHeight: CGFloat, minimumHeight: CGFloat, within visible: CGRect) -> CGRect {
        let height = min(max(preferredHeight, minimumHeight), visible.height)
        let width = min(current.width, visible.width)
        var frame = CGRect(x: current.minX, y: current.maxY - height, width: width, height: height)
        if frame.maxY > visible.maxY { frame.origin.y = visible.maxY - height }
        if frame.minY < visible.minY { frame.origin.y = visible.minY }
        if frame.maxX > visible.maxX { frame.origin.x = visible.maxX - width }
        if frame.minX < visible.minX { frame.origin.x = visible.minX }
        return frame
    }
}
