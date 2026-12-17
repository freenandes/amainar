import Foundation

/// How the view sorts its cards. The raw value is what Settings stores.
///
/// Amainar knows a window from its focus log: "Order opened" is when it first recorded you in the window (the window
/// you were in when Amainar started, then each window as you first went into it), "Last used" is when it last did.
/// Windows it hasn't recorded yet always come last, by app and title.
enum WindowOrder: String, CaseIterable, Identifiable, Sendable {
    /// The window you were in most recently first.
    case lastUsed
    /// Most focus time first; ties go to the one you were in more recently.
    case mostFocus
    /// Oldest first.
    case firstOpened

    static let `default`: WindowOrder = .lastUsed

    var id: Self { self }

    var label: String {
        switch self {
        case .lastUsed: Copy.Overlay.lastUsed
        case .mostFocus: Copy.Overlay.mostTimeSpent
        case .firstOpened: Copy.Overlay.orderOpened
        }
    }

    /// - Parameter tieBreaker: for items the order can't tell apart.
    func sorted<T>(_ items: [T], focus: (T) -> WindowFocus?, tieBreaker: (T, T) -> Bool) -> [T] {
        items.sorted { a, b in precedes(focus(a), focus(b)) ?? tieBreaker(a, b) }
    }

    /// True when `a` goes before `b`, false when after, nil when this order can't tell.
    private func precedes(_ a: WindowFocus?, _ b: WindowFocus?) -> Bool? {
        // Never recorded: nothing to order by.
        guard let a, let b else { return a == nil && b == nil ? nil : a != nil }
        switch self {
        case .lastUsed:
            return a.lastFocus == b.lastFocus ? nil : a.lastFocus > b.lastFocus
        case .mostFocus:
            if a.total != b.total { return a.total > b.total }
            return a.lastFocus == b.lastFocus ? nil : a.lastFocus > b.lastFocus
        case .firstOpened:
            return a.firstFocus == b.firstFocus ? nil : a.firstFocus < b.firstFocus
        }
    }
}
