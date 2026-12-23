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
    let thumbnailAspectRatio: CGFloat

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
        thumbnailAspectRatio = CardFormatting.thumbnailAspectRatio(window.frame.size)
    }
}

@Observable
@MainActor
final class OverlayModel {
    enum Notice {
        case thumbnailsOff
    }

    /// Always in `order`.
    private(set) var cards: [WindowCard]
    var thumbnails: [UUID: CGImage]
    var notice: Notice?
    /// Windows hidden from their card, listed in the header so they can be shown again.
    var hiddenCards: [WindowCard]

    /// The sentence you wrote on each card.
    var notes: [UUID: String] = [:]
    /// The card you're writing on. The note is saved once you're done.
    var editedNote: UUID? {
        didSet { if let oldValue, oldValue != editedNote { finishNote(oldValue) } }
    }

    /// Chosen in the header; changing it reorders the cards.
    var order: WindowOrder {
        didSet { if oldValue != order { orderChanged() } }
    }

    /// The window you were last in on each desktop when the view opened (`WindowsInFocus`).
    let windowsInFocus: Set<UUID>

    /// The permissions when the view opened, to tell why it shows no cards.
    let hasAccessibility: Bool
    let screenRecording: PermissionState

    /// Nil while there are cards.
    var emptyState: OverlayEmptyState? {
        guard cards.isEmpty else { return nil }
        return .reason(hasAccessibility: hasAccessibility, screenRecording: screenRecording, hiddenCount: hiddenCards.count)
    }

    /// Called after the order changes, to remember the choice.
    @ObservationIgnored var onOrderChange: ((WindowOrder) -> Void)?
    /// Called with a card's note, nil if it's now empty, once you're done writing it.
    @ObservationIgnored var onNoteChange: ((UUID, String?) -> Void)?

    init(
        cards: [WindowCard],
        thumbnails: [UUID: CGImage],
        notice: Notice?,
        hiddenCards: [WindowCard] = [],
        order: WindowOrder = .default,
        windowsInFocus: Set<UUID> = [],
        hasAccessibility: Bool = true,
        screenRecording: PermissionState = .allowed
    ) {
        self.cards = cards
        self.thumbnails = thumbnails
        self.notice = notice
        self.hiddenCards = hiddenCards
        self.order = order
        self.windowsInFocus = windowsInFocus
        self.hasAccessibility = hasAccessibility
        self.screenRecording = screenRecording
        self.cards = sorted(cards)
    }

    /// Only the windows in focus show at full strength, however long you spent in the others.
    func isFaded(_ card: WindowCard) -> Bool {
        !windowsInFocus.contains(card.id)
    }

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

    private func finishNote(_ id: UUID) {
        notes[id] = WindowNote.finished(notes[id])
        onNoteChange?(id, notes[id])
    }

    // MARK: - Ordering

    private func orderChanged() {
        cards = sorted(cards)
        onOrderChange?(order)
    }

    private func sorted(_ cards: [WindowCard]) -> [WindowCard] {
        order.sorted(
            cards,
            focus: \.focus,
            tieBreaker: { a, b in
                let byApp = a.appName.localizedStandardCompare(b.appName)
                return byApp == .orderedSame ? a.title.localizedStandardCompare(b.title) == .orderedAscending : byApp == .orderedAscending
            }
        )
    }
}
