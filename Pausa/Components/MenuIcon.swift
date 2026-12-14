import AppKit

extension NSImage {
    /// A copy at menu size: menus draw an image at its own size, and app icons come large.
    var menuIcon: NSImage {
        let small = (copy() as? NSImage) ?? self
        small.size = NSSize(width: 16, height: 16)
        return small
    }
}
