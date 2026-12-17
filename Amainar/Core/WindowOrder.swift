import Foundation

/// How the view orders its cards. The raw value is what Settings stores.
///
/// "Opened" means when Amainar first recorded you in the window, from its focus log: the window you were in when
/// Amainar started, then each window as you first went into it. Amainar can't know when a window it hasn't recorded
/// yet was opened, so those always come last, by app and title.
enum WindowOrder: String, CaseIterable, Identifiable, Sendable {
    /// Newest first.
    case recentlyOpened
    /// Most focus time first; ties go to the one you were in more recently.
    case mostFocus
    /// Oldest first.
    case firstOpened

    static let `default`: WindowOrder = .recentlyOpened

    var id: Self { self }

    /// Completes "18 windows ordered by …".
    var label: String {
        switch self {
        case .recentlyOpened: Copy.Overlay.recentlyOpened
        case .mostFocus: Copy.Overlay.mostFocus
        case .firstOpened: Copy.Overlay.firstOpened
        }
    }

    /// - Parameters:
    ///   - pinned: items that go first whatever the order (the windows in focus), ordered among themselves.
    ///   - tieBreaker: for items the order can't tell apart.
    func sorted<T>(
        _ items: [T],
        focus: (T) -> WindowFocus?,
        pinned: (T) -> Bool = { _ in false },
        tieBreaker: (T, T) -> Bool
    ) -> [T] {
        items.sorted { a, b in
            switch (pinned(a), pinned(b)) {
            case (true, false): return true
            case (false, true): return false
            default: return precedes(focus(a), focus(b)) ?? tieBreaker(a, b)
            }
        }
    }

    /// True when `a` goes before `b`, false when after, nil when this order can't tell.
    private func precedes(_ a: WindowFocus?, _ b: WindowFocus?) -> Bool? {
        // Never recorded: nothing to order by.
        guard let a, let b else { return a == nil && b == nil ? nil : a != nil }
        switch self {
        case .recentlyOpened:
            return a.firstFocus == b.firstFocus ? nil : a.firstFocus > b.firstFocus
        case .mostFocus:
            if a.total != b.total { return a.total > b.total }
            return a.lastFocus == b.lastFocus ? nil : a.lastFocus > b.lastFocus
        case .firstOpened:
            return a.firstFocus == b.firstFocus ? nil : a.firstFocus < b.firstFocus
        }
    }
}
