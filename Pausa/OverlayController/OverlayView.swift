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

    private let columns = [GridItem(.adaptive(minimum: 260, maximum: 340), spacing: 24, alignment: .top)]

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    if let notice = model.notice {
                        NoticeView(notice: notice, onOpenSetup: onOpenSetup)
                    }
                    if model.cards.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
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
                .padding(.horizontal, 56)
                .padding(.vertical, 48)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss) // clicking empty space closes the view
            }
            .scrollIndicators(.automatic)
        }
        .background(Color.black.opacity(0.35))
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Where were you?")
                    .font(.system(size: 28, weight: .semibold))
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(subtitle)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        if model.cards.count > 1 {
                            orderMenu
                        }
                    }
                    if model.cards.count > 1 {
                        Toggle("Currently in focus first", isOn: $model.inFocusFirst)
                            .toggleStyle(.checkbox)
                            .font(.callout)
                            .fixedSize()
                            .help("Show the last window you were in on each desktop first, whatever the order.")
                    }
                    if !model.hiddenCards.isEmpty {
                        hiddenMenu
                    }
                }
            }
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(shortcut.map { "\($0) or esc to close" } ?? "esc to close")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                Button(action: onOpenSettings) {
                    Label("Settings", systemImage: "gearshape")
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(",", modifiers: .command)
                .help("Pausa Settings (⌘,)")
            }
        }
    }

    /// Completes "18 windows ordered by …".
    private var orderMenu: some View {
        Menu {
            Picker("Order", selection: $model.order) {
                ForEach(WindowOrder.allCases) { order in
                    Text(order.label).tag(order)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(model.order.label)
                .font(.callout)
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .fixedSize()
        .help("How the windows are ordered")
    }

    /// Windows hidden from their card stay listed here until they close: pick one to show it again.
    /// Each reads as its card does: the app's icon and name, then the title.
    private var hiddenMenu: some View {
        Menu {
            ForEach(model.hiddenCards.sorted(by: Self.byAppThenTitle)) { card in
                Button { onShowHidden(card.id) } label: {
                    Label {
                        Text(card.menuTitle)
                    } icon: {
                        if let icon = card.appIcon { Image(nsImage: Self.menuIcon(icon)) }
                    }
                }
            }
            if model.hiddenCards.count > 1 {
                Divider()
                Button("Show All", action: onShowAllHidden)
            }
        } label: {
            Label("\(model.hiddenCards.count) hidden", systemImage: "eye.slash")
                .font(.callout)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .help("Windows you hid. Choose one to show it again.")
    }

    private static func byAppThenTitle(_ a: WindowCard, _ b: WindowCard) -> Bool {
        let byApp = a.appName.localizedStandardCompare(b.appName)
        return byApp == .orderedSame ? a.menuTitle.localizedStandardCompare(b.menuTitle) == .orderedAscending : byApp == .orderedAscending
    }

    /// App icons come large, and menus draw an image at its own size.
    private static func menuIcon(_ icon: NSImage) -> NSImage {
        let small = (icon.copy() as? NSImage) ?? NSImage(size: .zero)
        small.size = NSSize(width: 16, height: 16)
        return small
    }

    private var subtitle: String {
        switch model.cards.count {
        case 0: model.hiddenCards.isEmpty ? "No open windows" : "No windows shown"
        case 1: "1 window"
        default: "\(model.cards.count) windows ordered by"
        }
    }

    private var emptyMessage: String {
        if model.notice == .needsAccessibility { return "" }
        if model.hiddenCards.isEmpty { return "Nothing to show. Open some windows and come back." }
        return "Every open window is hidden. Choose one from “\(model.hiddenCards.count) hidden” above to show it again."
    }

    private var emptyState: some View {
        Text(emptyMessage)
            .font(.title3)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 200)
    }
}

private struct NoticeView: View {
    let notice: OverlayModel.Notice
    var onOpenSetup: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: notice == .needsAccessibility ? "lock" : "photo")
                .font(.title3)
            Text(message)
            Spacer()
            Button("Open Setup", action: onOpenSetup)
        }
        .padding(14)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var message: String {
        switch notice {
        case .needsAccessibility:
            "Pausa needs Accessibility access to see your windows."
        case .thumbnailsOff:
            "Thumbnails are off. Allow Screen Recording to see a preview of each window."
        }
    }
}
