import CoreGraphics
import Foundation
import Testing
@testable import Amainar

@MainActor
struct OverlayModelTests {
    func card(_ bundleID: String, title: String = "Window", focus: WindowFocus? = nil) -> WindowCard {
        WindowCard(window: CatalogWindow(
            id: UUID(), element: nil, pid: 1, bundleID: bundleID, appName: "App", appIcon: nil, title: title,
            document: nil, frame: .zero, isMinimized: false, isAppHidden: false, isOnOtherDesktop: false
        ), focus: focus)
    }

    let t0 = Date(timeIntervalSince1970: 1_000_000)

    /// Recorded from `first` to `last` seconds after t0, `total` seconds of focus.
    func focus(first: TimeInterval, last: TimeInterval, total: TimeInterval) -> WindowFocus {
        WindowFocus(total: total, lastFocus: t0 + last, firstFocus: t0 + first)
    }

    @Test func changingTheOrderReordersAndReportsTheChoice() {
        let opened = card("com.example.a", title: "Opened first", focus: focus(first: 0, last: 100, total: 30))
        let focused = card("com.example.b", title: "Most focus", focus: focus(first: 10, last: 20, total: 900))
        let newest = card("com.example.c", title: "Newest", focus: focus(first: 50, last: 60, total: 10))
        let model = OverlayModel(cards: [opened, focused, newest], thumbnails: [:], notice: nil)
        var reported: [WindowOrder] = []
        model.onOrderChange = { reported.append($0) }
        #expect(model.cards.map(\.id) == [opened.id, newest.id, focused.id])

        model.order = .mostFocus
        #expect(model.cards.map(\.id) == [focused.id, opened.id, newest.id])
        model.order = .firstOpened
        #expect(model.cards.map(\.id) == [opened.id, focused.id, newest.id])
        model.order = .firstOpened // unchanged: nothing to report
        #expect(reported == [.mostFocus, .firstOpened])
    }

    @Test func onlyTheWindowsInFocusAreAtFullStrength() {
        let here = card("com.example.a", title: "Here", focus: focus(first: 0, last: 20, total: 2))
        let otherDesktop = card("com.example.b", title: "Other desktop", focus: focus(first: 0, last: 10, total: 5))
        let long = card("com.example.c", title: "Long", focus: focus(first: 0, last: 5, total: 3600))
        let never = card("com.example.d", title: "Never")
        let model = OverlayModel(
            cards: [here, otherDesktop, long, never], thumbnails: [:], notice: nil,
            windowsInFocus: [here.id, otherDesktop.id]
        )
        #expect(!model.isFaded(here))
        #expect(!model.isFaded(otherDesktop))
        #expect(model.isFaded(long)) // however long you spent in it
        #expect(model.isFaded(never))
    }

    @Test func hidingACardRemovesItAndItsThumbnail() throws {
        let cards = [card("com.example.a"), card("com.example.b")]
        let image = try #require(CGImage.blank)
        let model = OverlayModel(cards: cards, thumbnails: [cards[0].id: image, cards[1].id: image], notice: nil)
        model.removeCards([cards[0].id])
        #expect(model.cards.map(\.id) == [cards[1].id])
        #expect(model.thumbnails.keys.sorted { $0.uuidString < $1.uuidString } == [cards[1].id])
    }

    @Test func excludingAnAppRemovesAllItsCards() {
        let cards = [card("com.google.Chrome"), card("com.apple.Notes"), card("com.google.chrome")]
        let hidden = card("com.google.Chrome")
        let model = OverlayModel(cards: cards, thumbnails: [:], notice: nil, hiddenCards: [hidden])
        let removed = model.removeCards(ofApp: "com.google.Chrome")
        #expect(removed == [cards[0].id, cards[2].id, hidden.id])
        #expect(model.cards.map(\.id) == [cards[1].id])
        #expect(model.hiddenCards.isEmpty)
    }

    @Test func aHiddenCardCanBeShownAgain() throws {
        let cards = [card("com.example.a", title: "A"), card("com.example.b", title: "B")]
        let image = try #require(CGImage.blank)
        let model = OverlayModel(cards: cards, thumbnails: [cards[0].id: image], notice: nil)

        model.hideCard(cards[0].id)
        #expect(model.cards.map(\.id) == [cards[1].id])
        #expect(model.hiddenCards.map(\.id) == [cards[0].id])
        #expect(model.thumbnails[cards[0].id] == nil) // no picture of a hidden window is kept

        model.showHiddenCard(cards[0].id)
        #expect(model.cards.map(\.id) == cards.map(\.id)) // never focused: by app, then title
        #expect(model.hiddenCards.isEmpty)
    }

    @Test func aNoteIsTrimmedAndReportedOnceYoureDoneWithIt() {
        let cards = [card("com.example.a"), card("com.example.b")]
        let model = OverlayModel(cards: cards, thumbnails: [:], notice: nil)
        var saved: [(UUID, String?)] = []
        model.onNoteChange = { saved.append(($0, $1)) }

        model.editedNote = cards[0].id
        model.notes[cards[0].id] = " Reply to Ana "
        #expect(saved.isEmpty) // still writing
        model.editedNote = cards[1].id // on to another card
        #expect(model.notes[cards[0].id] == "Reply to Ana")
        model.notes[cards[1].id] = "  "
        model.editedNote = nil
        #expect(model.notes[cards[1].id] == nil)
        #expect(saved.map(\.0) == cards.map(\.id))
        #expect(saved.map(\.1) == ["Reply to Ana", nil])
    }

    @Test func appsWithoutABundleIDCantBeExcluded() {
        let cards = [card(""), card("")]
        let model = OverlayModel(cards: cards, thumbnails: [:], notice: nil)
        #expect(!cards[0].canExcludeApp)
        #expect(model.removeCards(ofApp: "").isEmpty)
        #expect(model.cards.count == 2)
    }
}

private extension CGImage {
    static var blank: CGImage? {
        CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }
}
