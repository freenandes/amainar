import SwiftUI

struct OverlayView: View {
    @Bindable var model: OverlayModel
    /// Where this view is. Every display has one, with the cards of its own windows.
    var display = Display()
    /// e.g. "⌃⌥⌘P", shown in the close hint.
    var shortcut: String?
    var onSelect: (UUID) -> Void
    var onHide: (UUID) -> Void
    var onExcludeApp: (UUID) -> Void
    var onShowHidden: (UUID) -> Void
    var onDismiss: () -> Void
    var onOpenSettings: () -> Void
    var onOpenSetup: () -> Void
    var onOpenSystemSettings: (Permissions.Pane) -> Void

    private static let cardSpacing: CGFloat = 10
    private let columns = [GridItem(.adaptive(minimum: 300), spacing: cardSpacing, alignment: .top)]

    var cards: [WindowCard] { model.cards.filter { display.shows($0.frame) } }
    var hiddenCards: [WindowCard] { model.hiddenCards.filter { display.shows($0.frame) } }
    /// Nil while there are cards.
    var emptyState: OverlayEmptyState? {
        cards.isEmpty ? .reason(hasAccessibility: model.hasAccessibility, screenRecording: model.screenRecording, hiddenCount: hiddenCards.count) : nil
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header
                        if let notice = model.notice, !isMissingPermission {
                            NoticeView(notice: notice, onOpenSetup: onOpenSetup)
                                .forgivesNearMisses(model)
                        }
                        cards(in: scroll)
                    }
                    .padding(.horizontal, 32)
                    .padding(.vertical, 48)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .onTapGesture { // clicking empty space closes the view, or ends the note you're writing
                        if model.editedNote == nil { onDismiss() } else { withAnimation(.note) { model.editedNote = nil } }
                    }
                }
            }
            .scrollIndicators(.automatic)
            .overlay {
                if let emptyState {
                    EmptyStateView(state: emptyState, onShowAll: { hiddenCards.forEach { onShowHidden($0.id) } }, onOpenSystemSettings: onOpenSystemSettings)
                        .forgivesNearMisses(model)
                        .padding(.bottom, proxy.size.height * 0.12)
                }
            }
        }
        .background { SeaBackground() }
        .environment(\.colorScheme, .dark)
    }

    private func cards(in scroll: ScrollViewProxy) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Self.cardSpacing) {
            ForEach(cards) { card in
                WindowCardView(
                    card: card,
                    thumbnail: model.thumbnails[card.id],
                    isFaded: model.isFaded(card),
                    note: Binding { model.notes[card.id] ?? "" } set: { model.notes[card.id] = $0 },
                    isEditingNote: isEditingNote(card.id),
                    action: { onSelect(card.id) },
                    onHide: { onHide(card.id) },
                    onExcludeApp: { onExcludeApp(card.id) }
                )
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
                    // The field may open, or grow, past the bottom of the screen.
                    if model.editedNote == card.id { withAnimation(.note) { scroll.scrollTo(card.id) } }
                }
                .frame(maxHeight: .infinity, alignment: .top) // the space under a card shorter than its row is a gap too
                .forgivesNearMisses(model, within: Self.cardSpacing) // any further, a card would cover its neighbor's edge
            }
        }
    }

    private func isEditingNote(_ id: UUID) -> Binding<Bool> {
        Binding { model.editedNote == id } set: { isEditing in
            // A card done with its note leaves alone the one you went on to.
            if isEditing || model.editedNote == id { model.editedNote = isEditing ? id : nil }
        }
        .animation(.note)
    }

    /// Inset by the cards' padding, so the header lines up with what's in the cards.
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Copy.Overlay.title)
                .font(.largeTitle.bold())
                .forgivesNearMisses(model)
            HStack(spacing: 20) {
                Group {
                    if !cards.isEmpty {
                        Text(subtitle)
                    }
                    if cards.count > 1 {
                        sortPicker
                    }
                    if !hiddenCards.isEmpty {
                        HiddenWindowsMenu(cards: hiddenCards, onShow: onShowHidden)
                    }
                }
                .forgivesNearMisses(model)
                Spacer()
                Group {
                    Text(shortcut.map(Copy.Overlay.closeHint) ?? Copy.Overlay.escToClose)
                        .foregroundStyle(.secondary)
                    Button(Copy.MenuItems.settings, action: onOpenSettings)
                        .buttonStyle(.bordered)
                        .keyboardShortcut(",", modifiers: .command)
                        .help(Copy.Overlay.settingsHelp)
                }
                .forgivesNearMisses(model)
            }
        }
        .padding(.horizontal, 10)
    }

    private var sortPicker: some View {
        // The pop-up button brings the 5 pt between them.
        HStack(spacing: 0) {
            Text(Copy.Overlay.sort).accessibilityHidden(true)
            Picker(Copy.Overlay.sort, selection: $model.order) {
                ForEach(WindowOrder.allCases) { Text($0.label).tag($0) }
            }
            .labelsHidden()
            .buttonStyle(.borderless)
            .fixedSize()
        }
        .help(Copy.Overlay.sortHelp)
    }

    private var subtitle: String {
        cards.count == 1 ? Copy.Overlay.oneWindow : Copy.Overlay.windows(cards.count)
    }

    /// The empty state then says what the thumbnails notice would.
    private var isMissingPermission: Bool {
        if case .missingPermission = emptyState { true } else { false }
    }
}

private extension View {
    /// A click this close to a card, a control or text was probably meant for it, so it only ends the note you're
    /// writing: a click on clearly empty space closes the view.
    func forgivesNearMisses(_ model: OverlayModel, within distance: CGFloat = 16) -> some View {
        contentShape(Rectangle().inset(by: -distance)).onTapGesture { withAnimation(.note) { model.editedNote = nil } }
    }
}

extension Animation {
    /// A card changing height for its note, and the cards below making room.
    static let note = easeOut(duration: 0.2)
}

/// Why there are no cards, a little above the middle of the screen.
/// Quieter text is white at 80%, not `.secondary`, which is too faint over the light sea.
private struct EmptyStateView: View {
    let state: OverlayEmptyState
    var onShowAll: () -> Void
    var onOpenSystemSettings: (Permissions.Pane) -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text(message)
                .font(.title2.weight(.semibold))
            if let detail {
                Text(detail)
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.8))
            }
            actions
                .padding(.top, 16)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 520)
    }

    private var message: String {
        switch state {
        case .missingPermission: Copy.Overlay.cantSeeWindows
        case .allHidden(let count): Copy.Overlay.allHidden(count)
        case .nothingOpen: Copy.Overlay.nothingOpen
        }
    }

    private var detail: String? {
        switch state {
        case .missingPermission(_, needsReopen: true): Copy.Permissions.needsReopen
        case .missingPermission(.accessibility, _): Copy.Overlay.needsAccessibility
        case .missingPermission(.screenRecording, _): Copy.Overlay.needsScreenRecording
        case .allHidden: nil
        case .nothingOpen: Copy.Overlay.nothingOpenDetail
        }
    }

    @ViewBuilder private var actions: some View {
        switch state {
        case .missingPermission(_, needsReopen: true):
            Button(Copy.Permissions.reopen, action: Permissions.relaunch)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        case .missingPermission(let pane, _):
            Button(Copy.Permissions.openSystemSettings) { onOpenSystemSettings(pane) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        case .allHidden(let count):
            VStack(spacing: 10) {
                Button(Copy.Overlay.showAllHidden, action: onShowAll)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                Text(Copy.Overlay.pickFromHidden(count))
                    .foregroundStyle(.white.opacity(0.8))
            }
        case .nothingOpen:
            EmptyView()
        }
    }
}

/// Windows hidden from their card stay listed here until they close: pick one to show it again.
/// Each reads as its card does: the app's icon and name, then the title.
private struct HiddenWindowsMenu: View {
    let cards: [WindowCard]
    var onShow: (UUID) -> Void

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
                Button(Copy.Overlay.showAll) { cards.forEach { onShow($0.id) } }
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
