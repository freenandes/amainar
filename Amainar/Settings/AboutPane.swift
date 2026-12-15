import AppKit
import KeyboardShortcuts
import SwiftUI

/// What Amainar is, how to use it, and where to report a bug or help.
struct AboutPane: View {
    @State private var shortcut = KeyboardShortcuts.getShortcut(for: .togglePause)

    /// "0.1.0 (1)", as macOS's own About windows show it.
    private static let version: String = {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "") (\(info["CFBundleVersion"] as? String ?? ""))"
    }()

    var body: some View {
        VStack(spacing: 0) {
            header
            Form {
                Section(Copy.About.howTo) {
                    RowLabel(title: Copy.About.openTitle, caption: openCaption)
                    RowLabel(title: Copy.About.backTitle, caption: Copy.About.backCaption)
                    RowLabel(title: Copy.About.hideTitle, caption: Copy.About.hideCaption)
                }
                Section(Copy.About.links) {
                    let bugReport = AboutLinks.bugReport(appVersion: Self.version, macOS: ProcessInfo.processInfo.operatingSystemVersion)
                    LinkRow(title: Copy.About.reportBug, symbol: "ladybug", url: bugReport)
                    LinkRow(title: Copy.About.contribute, symbol: "hands.clap", url: AboutLinks.repository)
                    LinkRow(title: Copy.About.releaseNotes, symbol: "shippingbox", url: AboutLinks.releaseNotes)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)

            Text(Copy.About.copyright)
                .foregroundStyle(.secondary)
                .padding(.bottom, 20)
        }
        .onReceive(NotificationCenter.default.publisher(for: ShortcutModel.shortcutDidChange)) { _ in
            shortcut = KeyboardShortcuts.getShortcut(for: .togglePause)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 20) {
            AppHeader(title: Copy.About.name) {
                Text(Copy.About.version(Self.version))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(Copy.About.summary)
                    .fixedSize(horizontal: false, vertical: true)
                Label(Copy.nothingLeaves, systemImage: "lock.shield")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 30)
        .padding(.top, 20)
        .padding(.bottom, 10)
    }

    /// Names the real shortcut, live; without one, the menu bar icon.
    private var openCaption: String {
        shortcut.map { Copy.About.openCaption(shortcut: $0.description) } ?? Copy.Shortcut.noneCaption
    }
}

/// A form row that opens a web page: the pointing hand and the accent color on hover, like a link.
private struct LinkRow: View {
    let title: String
    let symbol: String
    let url: URL
    @State private var isHovered = false

    var body: some View {
        Link(destination: url) {
            HStack {
                // One width for every symbol, so the titles line up.
                Image(systemName: symbol)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(title)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .foregroundStyle(isHovered ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isHovered ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        .onHover { hovering in
            isHovered = hovering
            if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}
