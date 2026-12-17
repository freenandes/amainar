import SwiftUI

struct OverlayView: View {
    @Bindable var model: OverlayModel
    /// e.g. "⌃⌥⌘P", shown in the close hint.
    var shortcut: String?
    var onSelect: (UUID) -> Void
    var onHide: (UUID) -> Void
    var onExcludeApp: (UUID) -> Void
    var onShowHidden: (UUID) -> Void
    var onShowAllHidden: () -> Void
    var onDismiss: () -> Void
    var onOpenSettings: () -> Void
    var onOpenSetup: () -> Void

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 20, alignment: .top)]

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if let notice = model.notice {
                        NoticeView(notice: notice, onOpenSetup: onOpenSetup)
                    }
                    if model.cards.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                            ForEach(model.cards) { card in
                                WindowCardView(
                                    card: card,
                                    thumbnail: model.thumbnails[card.id],
                                    isFaded: model.isFaded(card),
                                    action: { onSelect(card.id) },
                                    onHide: { onHide(card.id) },
                                    onExcludeApp: { onExcludeApp(card.id) }
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 48)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss) // clicking empty space closes the view
            }
            .scrollIndicators(.automatic)
        }
        .background { SeaBackground() }
        .environment(\.colorScheme, .dark)
    }

    /// Inset by the cards' padding, so the header lines up with what's in the cards.
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Copy.Overlay.title)
                .font(.largeTitle.bold())
            HStack(spacing: 20) {
                Text(subtitle)
                if model.cards.count > 1 {
                    Picker(Copy.Overlay.sort, selection: $model.order) {
                        ForEach(WindowOrder.allCases) { Text($0.label).tag($0) }
                    }
                    .buttonStyle(.borderless)
                    .fixedSize()
                    .help(Copy.Overlay.sortHelp)
                }
                if !model.hiddenCards.isEmpty {
                    HiddenWindowsMenu(cards: model.hiddenCards, onShow: onShowHidden, onShowAll: onShowAllHidden)
                }
                Spacer()
                Text(shortcut.map(Copy.Overlay.closeHint) ?? Copy.Overlay.escToClose)
                    .foregroundStyle(.secondary)
                Button(Copy.Overlay.settings, action: onOpenSettings)
                    .buttonStyle(.bordered)
                    .keyboardShortcut(",", modifiers: .command)
                    .help(Copy.Overlay.settingsHelp)
            }
        }
        .padding(.horizontal, 10)
    }

    private var subtitle: String {
        switch model.cards.count {
        case 0: model.hiddenCards.isEmpty ? Copy.Overlay.noOpenWindows : Copy.Overlay.noWindowsShown
        case 1: Copy.Overlay.oneWindow
        default: Copy.Overlay.windows(model.cards.count)
        }
    }

    private var emptyMessage: String {
        if model.hiddenCards.isEmpty { return Copy.Overlay.nothingToShow }
        return Copy.Overlay.allHidden(model.hiddenCards.count)
    }

    private var emptyState: some View {
        Text(emptyMessage)
            .font(.title3)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 200)
    }
}

/// Windows hidden from their card stay listed here until they close: pick one to show it again.
/// Each reads as its card does: the app's icon and name, then the title.
private struct HiddenWindowsMenu: View {
    let cards: [WindowCard]
    var onShow: (UUID) -> Void
    var onShowAll: () -> Void

    var body: some View {
        Menu {
            ForEach(cards.sorted(by: Self.byAppThenTitle)) { card in
                Button { onShow(card.id) } label: {
                    Label {
                        Text(card.menuTitle)
                    } icon: {
                        if let icon = card.appIcon { Image(nsImage: icon.menuIcon) }
                    }
                }
            }
            if cards.count > 1 {
                Divider()
                Button(Copy.Overlay.showAll, action: onShowAll)
            }
        } label: {
            Text(Copy.Overlay.hidden(cards.count))
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .help(Copy.Overlay.hiddenHelp)
    }

    private static func byAppThenTitle(_ a: WindowCard, _ b: WindowCard) -> Bool {
        let byApp = a.appName.localizedStandardCompare(b.appName)
        return byApp == .orderedSame ? a.menuTitle.localizedStandardCompare(b.menuTitle) == .orderedAscending : byApp == .orderedAscending
    }
}

private struct NoticeView: View {
    let notice: OverlayModel.Notice
    var onOpenSetup: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "photo")
                .font(.title3)
            Text(message)
            Spacer()
            Button(Copy.Overlay.openSetup, action: onOpenSetup)
        }
        .padding(14)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var message: String {
        switch notice {
        case .thumbnailsOff:
            Copy.Overlay.thumbnailsOff
        }
    }
}
