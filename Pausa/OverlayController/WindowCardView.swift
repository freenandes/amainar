import SwiftUI

struct WindowCardView: View {
    let card: WindowCard
    let thumbnail: CGImage?
    /// De-emphasized: not the window you were last in on its desktop.
    var isFaded: Bool
    var action: () -> Void
    var onHide: () -> Void
    var onExcludeApp: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                thumbnailView
                details
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.white.opacity(isHovered ? 0.13 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isHovered ? Color.accentColor.opacity(0.8) : .white.opacity(0.08), lineWidth: isHovered ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(CardButtonStyle())
        .overlay(alignment: .topTrailing) { actionsButton }
        .contextMenu { actions }
        .opacity(isFaded && !isHovered ? 0.45 : 1)
        .saturation(isFaded && !isHovered ? 0.4 : 1)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { isHovered = $0 }
        .accessibilityLabel(accessibilityText)
        .accessibilityAction(named: "Hide This Window", onHide)
        .modifier(ExcludeAppAccessibilityAction(card: card, perform: onExcludeApp))
    }

    /// Pausa doesn't recognize private browser windows, so any card can be taken out of the view.
    @ViewBuilder private var actions: some View {
        Button("Hide This Window", systemImage: "eye.slash", action: onHide)
        if card.canExcludeApp {
            Button("Always Exclude \(card.appName)", systemImage: "nosign", action: onExcludeApp)
        }
    }

    /// Appears on hover, so cards stay plain; a right-click on the card opens the same menu.
    private var actionsButton: some View {
        Menu { actions } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(.black.opacity(0.6), in: Circle())
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Hide this window or exclude \(card.appName)")
        .padding(20)
        .opacity(isHovered ? 1 : 0)
        .allowsHitTesting(isHovered)
        .accessibilityHidden(true) // the card itself carries these actions
    }

    private var thumbnailView: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.05))
            if let thumbnail {
                Image(decorative: thumbnail, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(6)
            } else if let icon = card.appIcon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .opacity(0.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let badge {
                Text(badge)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(8)
            }
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var badge: String? {
        if card.isMinimized { return "Minimized" }
        if card.isOnOtherDesktop { return "Other desktop" }
        return nil
    }

    /// The app, so the window is recognizable at a glance, then the title, the file name and the focus time.
    /// The title and file name are shown in full.
    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let icon = card.appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 16, height: 16)
                }
                Text(card.appName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(card.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let document = card.documentName {
                Label(document, systemImage: "doc")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(CardFormatting.focusSummary(card.focus))
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
        }
    }

    /// What VoiceOver reads: the card's text, app first.
    private var accessibilityText: String {
        [card.appName, card.title, card.documentName, isFaded ? nil : "In focus", CardFormatting.focusSummary(card.focus)]
            .compactMap { $0 }
            .joined(separator: ". ")
    }
}

private struct ExcludeAppAccessibilityAction: ViewModifier {
    let card: WindowCard
    var perform: () -> Void

    func body(content: Content) -> some View {
        if card.canExcludeApp {
            content.accessibilityAction(named: "Always Exclude \(card.appName)", perform)
        } else {
            content
        }
    }
}

private struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}
