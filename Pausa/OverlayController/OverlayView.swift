import SwiftUI

struct OverlayView: View {
    let model: OverlayModel
    /// e.g. "⌃⌥⌘P", shown in the close hint.
    var shortcut: String?
    var onSelect: (UUID) -> Void
    var onHide: (UUID) -> Void
    var onExcludeApp: (UUID) -> Void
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
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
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

    private var subtitle: String {
        switch model.cards.count {
        case 0: "No open windows"
        case 1: "1 window"
        default: "\(model.cards.count) windows · most recent first"
        }
    }

    private var emptyState: some View {
        Text(model.notice == .needsAccessibility ? "" : "Nothing to show. Open some windows and come back.")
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
