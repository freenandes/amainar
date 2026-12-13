import CoreGraphics
import Foundation
import Testing
@testable import Pausa

@MainActor
struct OverlayModelTests {
    func card(_ bundleID: String, title: String = "Window") -> WindowCard {
        WindowCard(window: CatalogWindow(
            id: UUID(), element: nil, pid: 1, bundleID: bundleID, appName: "App", appIcon: nil, title: title,
            document: nil, frame: .zero, isMinimized: false, isAppHidden: false, isOnOtherDesktop: false
        ), focus: nil)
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

        model.showHiddenCard(cards[0].id) { $0.sorted { $0.title < $1.title } }
        #expect(model.cards.map(\.id) == cards.map(\.id))
        #expect(model.hiddenCards.isEmpty)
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
