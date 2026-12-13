import Foundation

/// The windows "in focus": the window you were last in on each desktop, however briefly. They're the ones the
/// view shows at full strength, and first when you ask for it. Pure, so it's unit-tested: whether two windows
/// share a desktop is the caller's to answer (Accessibility only lists the desktop on screen).
enum WindowsInFocus {
    /// `window` just got focus: it takes the place of the window in focus on its own desktop, and every other
    /// desktop keeps its own.
    static func focus(_ window: UUID, in windows: Set<UUID>, sharesDesktop: (UUID) -> Bool) -> Set<UUID> {
        var result = windows.filter { $0 != window && !sharesDesktop($0) }
        result.insert(window)
        return result
    }
}
