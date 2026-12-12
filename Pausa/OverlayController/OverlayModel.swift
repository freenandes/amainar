import AppKit
import Observation

struct WindowCard: Identifiable {
    let id: UUID
    let appName: String
    let appIcon: NSImage?
    let title: String
    let documentName: String?
    let focus: WindowFocus?
    let isMinimized: Bool
    let isOnOtherDesktop: Bool

    var isBarelyStarted: Bool { FocusStats.isBarelyStarted(focus) }

    init(window: CatalogWindow, focus: WindowFocus?) {
        id = window.id
        appName = window.appName
        appIcon = window.appIcon
        title = CardFormatting.title(window.title, appName: window.appName)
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
    let now: Date

    init(cards: [WindowCard], thumbnails: [UUID: CGImage], notice: Notice?, now: Date) {
        self.cards = cards
        self.thumbnails = thumbnails
        self.notice = notice
        self.now = now
    }
}
