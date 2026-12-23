import AppKit
import SwiftUI
import Testing
@testable import Amainar

@MainActor
struct OverlayViewTests {
    func card(_ index: Int, title: String, frame: CGRect = .zero, isOnOtherDesktop: Bool = false) -> WindowCard {
        WindowCard(window: CatalogWindow(
            id: UUID(), element: nil, pid: 1, bundleID: "com.example.\(index)", appName: "App \(index)", appIcon: nil,
            title: title, document: nil, frame: frame, isMinimized: false, isAppHidden: false,
            isOnOtherDesktop: isOnOtherDesktop
        ), focus: WindowFocus(total: Double(index) * 600, lastFocus: .now, firstFocus: .now))
    }

    func image(width: Int, height: Int) -> CGImage? {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.setFillColor(CGColor(gray: 0.92, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context?.makeImage()
    }

    /// Renders the view into $TMPDIR/AmainarSnapshots/overlay.png, to look at the layout without running the app.
    @Test func rendersTheHeaderAndCards() async throws {
        let cards = [
            card(1, title: "Calendário Google - Semana de 14 de dezembro de 2026"),
            card(2, title: "Cards component spec", isOnOtherDesktop: true),
            card(3, title: "A tall window"),
            card(4, title: "No thumbnail", isOnOtherDesktop: true),
            card(5, title: "Desktop — Local"),
        ]
        var thumbnails: [UUID: CGImage] = [:]
        thumbnails[cards[0].id] = image(width: 2560, height: 1409)
        thumbnails[cards[1].id] = image(width: 2400, height: 1600)
        thumbnails[cards[2].id] = image(width: 900, height: 1400)
        thumbnails[cards[4].id] = image(width: 2412, height: 1366)
        let model = OverlayModel(
            cards: cards, thumbnails: thumbnails, notice: nil, hiddenCards: [card(6, title: "Hidden")],
            windowsInFocus: [cards[0].id, cards[4].id]
        )
        model.notes = [
            cards[1].id: "Pick the shadow",
            cards[2].id: "Compare the two card layouts, then answer Ana about the 10 px gap before the review on Friday, and send her the file",
        ]
        let window = TestWindows.make(NSRect(x: 0, y: 0, width: 1512, height: 900))
        defer { window.close() }
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: OverlayView(
            model: model, shortcut: "⌃⌥⌘P", onSelect: { _ in }, onHide: { _ in }, onExcludeApp: { _ in },
            onShowHidden: { _ in }, onDismiss: {}, onOpenSettings: {}, onOpenSetup: {},
            onOpenSystemSettings: { _ in }
        ))
        try await Task.sleep(for: .milliseconds(300))
        SettingsWindowTests.snapshot(window, "overlay")
        #expect(window.contentView?.fittingSize.width ?? 0 > 0)
    }

    /// Each display has the cards, the hidden windows and the empty state of its own windows, whatever the others have.
    /// Renders the first two into $TMPDIR/AmainarSnapshots/display-*.png.
    @Test func everyDisplayShowsItsOwnWindows() async throws {
        let screens = [DisplayTests.laptop, DisplayTests.left, DisplayTests.above]
        let onLaptop = [card(1, title: "Inbox", frame: DisplayTests.onLaptop)]
        let onLeft = [
            card(2, title: "Every display", frame: DisplayTests.onLeft),
            card(3, title: "On another desktop of the same display", frame: DisplayTests.onLeft, isOnOtherDesktop: true),
        ]
        let hidden = card(4, title: "Hidden", frame: DisplayTests.onAbove)
        let model = OverlayModel(cards: onLaptop + onLeft, thumbnails: [:], notice: nil, hiddenCards: [hidden], order: .mostFocus)
        var view = OverlayView(
            model: model, shortcut: "⌃⌥⌘P", onSelect: { _ in }, onHide: { _ in }, onExcludeApp: { _ in },
            onShowHidden: { _ in }, onDismiss: {}, onOpenSettings: {}, onOpenSetup: {}, onOpenSystemSettings: { _ in }
        )
        var shown: [[UUID]] = []
        for display in Display.all(screens) {
            view.display = display
            shown.append(view.cards.map(\.id))
            #expect(view.hiddenCards.map(\.id) == (display.index == 2 ? [hidden.id] : []))
            #expect(view.emptyState == (display.index == 2 ? .allHidden(count: 1) : nil))
            guard display.index < 2 else { continue }
            let window = TestWindows.make(CGRect(origin: .zero, size: screens[display.index].size))
            defer { window.close() }
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = NSHostingView(rootView: view)
            try await Task.sleep(for: .milliseconds(300))
            SettingsWindowTests.snapshot(window, "display-\(display.index)")
        }
        #expect(shown == [onLaptop.map(\.id), onLeft.reversed().map(\.id), []])

        // Unplug the monitors: the laptop has them all.
        view.display = Display.all([DisplayTests.laptop])[0]
        #expect(view.cards.count == 3)
        #expect(view.hiddenCards.count == 1)
    }

    /// What you type goes to the card's note; Return keeps it, and so does Esc, without closing the view.
    @Test(arguments: ["insertNewline:", "cancelOperation:"])
    func writesANote(finish: String) async throws {
        let card = card(1, title: "Claude")
        let model = OverlayModel(cards: [card], thumbnails: [:], notice: nil)
        var dismissed = false
        let window = TestWindows.make(NSRect(x: 0, y: 0, width: 800, height: 600))
        defer { window.close() }
        window.contentView = NSHostingView(rootView: OverlayView(
            model: model, shortcut: nil, onSelect: { _ in }, onHide: { _ in }, onExcludeApp: { _ in },
            onShowHidden: { _ in }, onDismiss: { dismissed = true }, onOpenSettings: {}, onOpenSetup: {},
            onOpenSystemSettings: { _ in }
        ))
        try await Task.sleep(for: .milliseconds(200))
        model.editedNote = card.id
        try await Task.sleep(for: .milliseconds(200))
        let field = try #require(window.firstResponder as? NSTextView)
        field.insertText("Hi", replacementRange: field.selectedRange())
        field.doCommand(by: NSSelectorFromString(finish)) // what the key does in a text field, whatever the keyboard
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.notes[card.id] == "Hi")
        #expect(model.editedNote == nil)
        #expect(!(window.firstResponder is NSTextView))
        #expect(!dismissed)
    }

    /// Renders each empty state over the light and the dark sea into $TMPDIR/AmainarSnapshots/empty-*.png.
    @Test func rendersTheEmptyStates() async throws {
        let models = [
            "permission": OverlayModel(cards: [], thumbnails: [:], notice: .thumbnailsOff, screenRecording: .missing),
            "hidden": OverlayModel(cards: [], thumbnails: [:], notice: nil, hiddenCards: [card(1, title: "A"), card(2, title: "B")]),
            "nothing": OverlayModel(cards: [], thumbnails: [:], notice: nil),
        ]
        let appearance = NSApp.appearance
        defer { NSApp.appearance = appearance }
        for (mode, name) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: name)
            for (state, model) in models {
                let window = TestWindows.make(NSRect(x: 0, y: 0, width: 1512, height: 900))
                defer { window.close() }
                window.appearance = NSAppearance(named: .darkAqua)
                let view = OverlayView(
                    model: model, shortcut: "⌃⌥⌘P", onSelect: { _ in }, onHide: { _ in }, onExcludeApp: { _ in },
                    onShowHidden: { _ in }, onDismiss: {}, onOpenSettings: {}, onOpenSetup: {},
                    onOpenSystemSettings: { _ in }
                )
                window.contentView = NSHostingView(rootView: view)
                try await Task.sleep(for: .milliseconds(300))
                SettingsWindowTests.snapshot(window, "empty-\(state)-\(mode)")
                #expect(view.emptyState != nil)
            }
        }
    }
}
