import AppKit
import Observation

struct WindowCard: Identifiable {
    let id: UUID
    /// Empty when the app has none, which then can't be excluded.
    let bundleID: String
    let appName: String
    let appIcon: NSImage?
    let title: String
    /// "Google Chrome — Inbox": app and title on one line, for the menu of hidden windows.
    let menuTitle: String
    let documentName: String?
    let focus: WindowFocus?
    let isMinimized: Bool
    let isOnOtherDesktop: Bool

    var canExcludeApp: Bool { !bundleID.isEmpty }

    init(window: CatalogWindow, focus: WindowFocus?) {
        id = window.id
        bundleID = window.bundleID
        appName = window.appName
        appIcon = window.appIcon
        title = CardFormatting.title(window.title)
        menuTitle = CardFormatting.menuTitle(title, appName: window.appName)
        documentName = CardFormatting.documentName(window.document, title: window.title)
        self.focus = focus
        isMinimized = window.isMinimized
        isOnOtherDesktop = window.isOnOtherDesktop
    }
}

@Observable
@MainActor
final class OverlayModel {
    enum Notice {
        case needsAccessibility
        case thumbnailsOff
    }

    /// Always in `order`.
    private(set) var cards: [WindowCard]
    var thumbnails: [UUID: CGImage]
    var notice: Notice?
    /// Windows hidden from their card, listed in the header so they can be shown again.
    var hiddenCards: [WindowCard]

    /// Chosen in the header; changing it reorders the cards.
    var order: WindowOrder {
        didSet { if oldValue != order { orderChanged() } }
    }

    /// The windows in focus go first, whatever the order.
    var inFocusFirst: Bool {
        didSet { if oldValue != inFocusFirst { orderChanged() } }
    }

    /// The window you were last in on each desktop when the view opened (`WindowsInFocus`).
    let windowsInFocus: Set<UUID>

    /// Called after the order or "currently in focus first" changes, to remember the choice.
    @ObservationIgnored var onOrderChange: ((WindowOrder, _ inFocusFirst: Bool) -> Void)?

    init(
        cards: [WindowCard],
        thumbnails: [UUID: CGImage],
        notice: Notice?,
        hiddenCards: [WindowCard] = [],
        order: WindowOrder = .default,
        inFocusFirst: Bool = false,
        windowsInFocus: Set<UUID> = []
    ) {
        self.cards = cards
        self.thumbnails = thumbnails
        self.notice = notice
        self.hiddenCards = hiddenCards
        self.order = order
        self.inFocusFirst = inFocusFirst
        self.windowsInFocus = windowsInFocus
        self.cards = sorted(cards)
    }

    /// Only the windows in focus show at full strength, however long you spent in the others.
    func isFaded(_ card: WindowCard) -> Bool {
        !windowsInFocus.contains(card.id)
    }

    /// Adds cards to the grid, in order.
    func addCards(_ newCards: [WindowCard]) {
        cards = sorted(cards + newCards)
    }

    /// Takes cards off the grid, with their thumbnails.
    func removeCards(_ ids: Set<UUID>) {
        cards.removeAll { ids.contains($0.id) }
        hiddenCards.removeAll { ids.contains($0.id) }
        for id in ids { thumbnails[id] = nil }
    }

    /// Takes every card of an app off the grid and out of the hidden list; returns their IDs.
    @discardableResult
    func removeCards(ofApp bundleID: String) -> Set<UUID> {
        guard !bundleID.isEmpty else { return [] }
        let ids = Set((cards + hiddenCards).filter { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame }.map(\.id))
        removeCards(ids)
        return ids
    }

    /// Moves a card from the grid to the hidden list, without its thumbnail.
    func hideCard(_ id: UUID) {
        guard let index = cards.firstIndex(where: { $0.id == id }) else { return }
        hiddenCards.append(cards.remove(at: index))
        thumbnails[id] = nil
    }

    /// Moves a hidden card back to the grid, in order.
    func showHiddenCard(_ id: UUID) {
        guard let index = hiddenCards.firstIndex(where: { $0.id == id }) else { return }
        addCards([hiddenCards.remove(at: index)])
    }

    // MARK: - Ordering

    private func orderChanged() {
        cards = sorted(cards)
        onOrderChange?(order, inFocusFirst)
    }

    private func sorted(_ cards: [WindowCard]) -> [WindowCard] {
        let pinned = inFocusFirst ? windowsInFocus : []
        return order.sorted(
            cards,
            focus: \.focus,
            pinned: { pinned.contains($0.id) },
            tieBreaker: { a, b in
                let byApp = a.appName.localizedStandardCompare(b.appName)
                return byApp == .orderedSame ? a.title.localizedStandardCompare(b.title) == .orderedAscending : byApp == .orderedAscending
            }
        )
    }
}
