import SwiftUI

struct WindowCardView: View {
    let card: WindowCard
    let thumbnail: CGImage?
    /// Behind: not the window you were last in on its desktop, so its thumbnail is dimmed.
    var isFaded: Bool
    @Binding var note: String
    @Binding var isEditingNote: Bool
    var action: () -> Void
    var onHide: () -> Void
    var onExcludeApp: () -> Void

    @State private var isHovered = false
    @State private var isPressed = false

    private var hasNote: Bool { isEditingNote || !note.isEmpty }
    /// You're pointing at the card or writing on it.
    private var isLifted: Bool { isHovered || isEditingNote }

    var body: some View {
        VStack(spacing: 0) {
            windowButton
            if hasNote {
                CardNoteView(text: $note, isEditing: $isEditingNote)
                    .padding([.horizontal, .bottom], 10)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: action)
            }
        }
        .background { if isLifted { glass } }
        .scaleEffect(isPressed ? 0.98 : 1)
        .overlay(alignment: .topTrailing) { actionsButton }
        .contextMenu { actions }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { isHovered = $0 }
    }

    /// The window's part of the card: a click goes to it.
    private var windowButton: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                thumbnailView
                    .opacity(isFaded && !isLifted ? 0.6 : 1)
                CardDetails(card: card)
                    .padding([.horizontal, .top], 10)
                    .padding(.bottom, hasNote ? 6 : 20)
            }
            .padding([.horizontal, .top], 10)
            .padding(Self.slack)
            .contentShape(Self.shape.inset(by: Self.slack))
        }
        .buttonStyle(CardButtonStyle(isPressed: $isPressed))
        .padding(-Self.slack)
        .overlay(alignment: .trailingLastTextBaseline) { noteAccessory.padding(.trailing, 20) }
        .accessibilityLabel(accessibilityText)
        .accessibilityAction(named: noteActionTitle) { isEditingNote = true }
        .accessibilityAction(named: Copy.Card.hide, onHide)
        .modifier(ExcludeAppAccessibilityAction(card: card, perform: onExcludeApp))
    }

    /// At the end of the focus time's line, on its baseline: a way to start a note while you point at the card, then
    /// how much still fits once it's nearly full.
    @ViewBuilder private var noteAccessory: some View {
        let left = WindowNote.maxLength - note.count
        if isEditingNote, left <= 40 {
            Text(Copy.Card.charactersLeft(left))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        } else if isHovered, !hasNote {
            Button(Copy.Card.addNote) { isEditingNote = true }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityHidden(true) // the card itself carries this action
        }
    }

    private var noteActionTitle: String { note.isEmpty ? Copy.Card.addNote : Copy.Card.editNote }

    /// Amainar doesn't recognize private browser windows, so any card can be taken out of the view.
    @ViewBuilder private var actions: some View {
        Button(noteActionTitle, systemImage: "square.and.pencil") { isEditingNote = true }
        Divider()
        Button(Copy.Card.hide, systemImage: "eye.slash", action: onHide)
        if card.canExcludeApp {
            Button(Copy.Card.alwaysExclude(card.appName), systemImage: "nosign", action: onExcludeApp)
        }
    }

    private static let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    /// A pressed card shrinks, but not away from a pointer at its edge: the button reaches this far past it.
    private static let slack: CGFloat = 8

    /// A lifted card sits on glass, off the sea.
    @ViewBuilder private var glass: some View {
        if #available(macOS 26.0, *) {
            Color.clear
                .glassEffect(.regular, in: Self.shape)
                .shadow(color: .black.opacity(0.25), radius: 24, y: 18)
        } else {
            Self.shape
                .fill(.ultraThinMaterial)
                .overlay(Self.shape.strokeBorder(.white.opacity(0.3), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.25), radius: 24, y: 18)
        }
    }

    /// Appears on hover, so cards stay plain; a right-click on the card opens the same menu.
    private var actionsButton: some View {
        Menu { actions } label: {
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                // Like the system's buttons over photos: the dark fill shows on light thumbnails, the light rim on dark ones.
                .background(.thickMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Copy.Card.actionsHelp(card.appName))
        .padding(20)
        .opacity(isHovered ? 1 : 0)
        .allowsHitTesting(isHovered)
        .accessibilityHidden(true) // the card itself carries these actions
    }

    /// The window as it looks, at its own proportions, no taller than it is wide.
    /// Without a thumbnail, the app's icon on a 16:10 tile.
    /// Sized from the window, so a picture that arrives after the view opens fades in without moving the grid.
    private var thumbnailView: some View {
        ZStack {
            if let thumbnail {
                Image(decorative: thumbnail, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(.black.opacity(0.1)))
                    .transition(.opacity)
            } else {
                RoundedRectangle(cornerRadius: 2)
                    .fill(.white.opacity(0.05))
                    .overlay {
                        if let icon = card.appIcon {
                            Image(nsImage: icon).resizable().frame(width: 56, height: 56).opacity(0.5)
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(card.thumbnailAspectRatio, contentMode: .fit)
        .animation(.easeOut(duration: 0.2), value: thumbnail == nil)
    }

    /// What VoiceOver reads: the card's text, app first.
    private var accessibilityText: String {
        [card.appName, card.title, card.documentName, isFaded ? nil : Copy.Card.inFocus, CardFormatting.focusSummary(card.focus)]
            .compactMap { $0 }
            .joined(separator: ". ")
    }
}

/// The app and where the window is, so it's recognizable at a glance, then the title, the file name and the
/// focus time. The title and file name are shown in full.
private struct CardDetails: View {
    let card: WindowCard

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                if let icon = card.appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 16, height: 16)
                }
                Text(card.appName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let place = CardFormatting.place(isMinimized: card.isMinimized, isOnOtherDesktop: card.isOnOtherDesktop) {
                    Text(place)
                        .font(.subheadline)
                }
            }
            Text(card.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let document = card.documentName {
                Label(document, systemImage: "doc")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(CardFormatting.focusSummary(card.focus))
                .font(.subheadline.weight(.semibold))
                .padding(.top, 5) // keeps "Add Note", on the same line, clear of the title
        }
        .foregroundStyle(.secondary)
    }
}

private struct ExcludeAppAccessibilityAction: ViewModifier {
    let card: WindowCard
    var perform: () -> Void

    func body(content: Content) -> some View {
        if card.canExcludeApp {
            content.accessibilityAction(named: Copy.Card.alwaysExclude(card.appName), perform)
        } else {
            content
        }
    }
}

/// Tells the card it's pressed, so all of it shrinks, its note included.
private struct CardButtonStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { isPressed = configuration.isPressed }
    }
}
