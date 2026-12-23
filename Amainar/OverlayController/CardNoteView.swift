import SwiftUI

/// The sentence you wrote on a card, two lines of it until you ask for more. Click it to edit it where it is: the
/// field draws text just as `Text` does, so nothing moves.
struct CardNoteView: View {
    @Binding var text: String
    @Binding var isEditing: Bool

    @State private var isExpanded = false
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    private static let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
    private static let padding = CGSize(width: 10, height: 6)

    var body: some View {
        content
            .padding(.horizontal, Self.padding.width)
            .padding(.vertical, Self.padding.height)
            .background(.white.opacity(isEditing ? 0.12 : isHovered ? 0.08 : 0), in: Self.shape)
            .overlay { if isEditing { focusRing } }
            .contentShape(Self.shape)
            .onHover { isHovered = $0 }
            .onTapGesture { isEditing = true }
    }

    /// The card grows and shrinks smoothly, but its text is swapped at once: it's in the same place.
    @ViewBuilder private var content: some View {
        if isEditing {
            field.transition(.identity)
        } else if isExpanded {
            wholeText.transition(.identity)
        } else {
            collapsedText.transition(.identity)
        }
    }

    private var focusRing: some View {
        Self.shape
            .inset(by: -1.5)
            .stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
    }

    // MARK: - Writing

    private var field: some View {
        TextField(Copy.Card.addNote, text: $text, prompt: Text(verbatim: ""), axis: .vertical)
            .textFieldStyle(.plain)
            .background(alignment: .leading) { // the field's own prompt is too faint over the sea
                if text.isEmpty { Text(Copy.Card.notePrompt).foregroundStyle(.white.opacity(0.6)).accessibilityHidden(true) }
            }
            .tint(.white) // the caret, which in blue would get lost in the sea
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onChange(of: isFocused) {
                if isFocused { placeCaret() } else { isEditing = false }
            }
            .onChange(of: text) { editor?.trim(to: WindowNote.maxLength) }
            .onSubmit { isEditing = false }
            .onExitCommand { isEditing = false }
            .onDisappear { isExpanded = false }
    }

    /// The text view behind the field, which SwiftUI gives no other way to until macOS 15.
    private var editor: NSTextView? {
        NSApp.windows.first(where: \.isKeyWindow)?.firstResponder as? NSTextView
    }

    /// Where you clicked the text, or after it if you came from elsewhere. On its own, the field would select everything.
    private func placeCaret() {
        guard let editor, let window = editor.window else { return }
        let pointer = editor.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let isOnText = editor.bounds.insetBy(dx: -Self.padding.width, dy: -Self.padding.height).contains(pointer)
        let index = isOnText ? editor.characterIndexForInsertion(at: pointer) : editor.string.utf16.count
        editor.setSelectedRange(NSRange(location: index, length: 0))
    }

    // MARK: - Reading

    /// The first two lines, the second one cut short for "More" if there's more.
    private var collapsedText: some View {
        wholeText
            .lineLimit(2)
            .hidden()
            .overlay(alignment: .topLeading) {
                ViewThatFits(in: .vertical) {
                    wholeText
                    GeometryReader { cutText(width: $0.size.width) }
                }
            }
    }

    /// `Text` would put its "…" at the very end of the second line, under "More". So the second line is a text of its
    /// own, from where the first one breaks.
    private func cutText(width: CGFloat) -> some View {
        let font = NSFont.preferredFont(forTextStyle: .body)
        let typesetter = CTTypesetterCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let lineBreak = String.Index(utf16Offset: CTTypesetterSuggestLineBreak(typesetter, 0, width), in: text)
        return VStack(alignment: .leading, spacing: 0) {
            Text(text[..<lineBreak].trimmingCharacters(in: .whitespacesAndNewlines)).fixedSize()
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(text[lineBreak...]).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                moreButton
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var wholeText: some View {
        Text(text).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var moreButton: some View {
        Button(Copy.Card.more) { withAnimation(.note) { isExpanded = true } }
            .buttonStyle(.plain)
            .fontWeight(.semibold)
    }
}

extension NSTextView {
    /// Takes back what you typed or pasted past `maxLength`, right before the caret, as if you had deleted it: what was
    /// there and the caret stay put.
    func trim(to maxLength: Int) {
        let excess = string.count - maxLength
        guard excess > 0 else { return }
        let caret = selectedRange().location
        let length = String((string as NSString).substring(to: caret).suffix(excess)).utf16.count
        insertText("", replacementRange: NSRange(location: caret - length, length: length))
    }
}
