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

    var isBarelyStarted: Bool { FocusStats.isBarelyStarted(focus) }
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

    var cards: [WindowCard]
    var thumbnails: [UUID: CGImage]
    var notice: Notice?
    /// Windows hidden from their card, listed in the header so they can be shown again.
    var hiddenCards: [WindowCard]

    init(cards: [WindowCard], thumbnails: [UUID: CGImage], notice: Notice?, hiddenCards: [WindowCard] = []) {
        self.cards = cards
        self.thumbnails = thumbnails
        self.notice = notice
        self.hiddenCards = hiddenCards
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

    /// Moves a hidden card back to the grid, in `order`.
    func showHiddenCard(_ id: UUID, order: ([WindowCard]) -> [WindowCard]) {
        guard let index = hiddenCards.firstIndex(where: { $0.id == id }) else { return }
        cards = order(cards + [hiddenCards.remove(at: index)])
    }
}
