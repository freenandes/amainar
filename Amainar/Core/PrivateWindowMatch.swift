import CoreGraphics

/// Finds which of a browser's windows is the one Amainar sees, from what the browser says about each of its windows.
/// Pure, so it's unit-tested.
enum PrivateWindowMatch {
    struct Window: Equatable, Sendable {
        let title: String
        let frame: CGRect
        let isPrivate: Bool
    }

    /// Nil when unsure: no window has this frame, or a private and a normal one both match it.
    static func isPrivate(title: String, frame: CGRect, among windows: [Window]) -> Bool? {
        let sameFrame = windows.filter { $0.frame == frame }
        let sameTitle = sameFrame.filter { $0.title == title }
        let modes = Set((sameTitle.isEmpty ? sameFrame : sameTitle).map(\.isPrivate))
        return modes.count == 1 ? modes.first : nil
    }
}
