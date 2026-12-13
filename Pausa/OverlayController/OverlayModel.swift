import AppKit
import Observation

struct WindowCard: Identifiable {
    let id: UUID
    /// Empty when the app has none, which then can't be excluded.
    let bundleID: String
    let appName: String
    let appIcon: NSImage?
    let title: String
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

    init(cards: [WindowCard], thumbnails: [UUID: CGImage], notice: Notice?) {
        self.cards = cards
        self.thumbnails = thumbnails
        self.notice = notice
    }

    /// Takes cards off the grid, with their thumbnails.
    func removeCards(_ ids: Set<UUID>) {
        cards.removeAll { ids.contains($0.id) }
        for id in ids { thumbnails[id] = nil }
    }

    /// Takes every card of an app off the grid; returns their IDs.
    @discardableResult
    func removeCards(ofApp bundleID: String) -> Set<UUID> {
        guard !bundleID.isEmpty else { return [] }
        let ids = Set(cards.filter { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame }.map(\.id))
        removeCards(ids)
        return ids
    }
}
