import SwiftUI

/// A form row's title, with an optional caption under it.
struct RowLabel: View {
    let title: String
    var caption: String?
    /// Text the caption reserves room for without showing it, so the row's height doesn't change
    /// while the caption does.
    var reservedCaption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if caption != nil || reservedCaption != nil {
                ZStack(alignment: .topLeading) {
                    if let reservedCaption {
                        Text(reservedCaption).hidden().accessibilityHidden(true)
                    }
                    if let caption {
                        Text(caption)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A form row's control centered beside its title and caption, as in System Settings. The grouped
/// form style puts it on the title's baseline instead, which crowds it against the row's top edge.
struct CenteredRowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 16) {
            configuration.label
            Spacer(minLength: 0)
            configuration.content
        }
        .accessibilityElement(children: .contain)
    }
}

extension LabeledContentStyle where Self == CenteredRowStyle {
    static var centeredRow: Self { .init() }
}

/// A switch with a title and an optional caption.
struct ToggleRow: View {
    let title: String
    var caption: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            RowLabel(title: title, caption: caption)
        }
        .toggleStyle(.switch)
    }
}

/// "Check for updates", off until the user turns it on: Settings and the welcome window both offer it.
struct CheckForUpdatesRow: View {
    @Bindable var updates = UpdateCheck.shared

    var body: some View {
        ToggleRow(title: Copy.Updates.title, caption: Copy.Updates.caption, isOn: $updates.isOn)
    }
}

/// "Open at login", through the system's login items (System Settings › General › Login Items, or
/// Login Items & Extensions from macOS 15).
/// Reads the real state there, so removing Amainar from that list turns the switch off.
struct OpenAtLoginRow: View {
    @State private var isOn = LoginItem.isEnabled
    @State private var error: String?
    var live = LiveRefresh.shared

    var body: some View {
        // A closure: passing `setEnabled` itself crashes Xcode 26.6's Swift compiler.
        ToggleRow(title: Copy.General.openAtLogin, caption: error, isOn: Binding(get: { isOn }, set: { setEnabled($0) }))
            .onAppear(perform: refresh)
            .onChange(of: live.tick) { refresh() }
    }

    private func setEnabled(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            error = nil
        } catch {
            Log.app.notice("login item change failed: \(error.localizedDescription, privacy: .public)")
            self.error = Copy.General.loginItemError()
        }
        refresh()
    }

    private func refresh() {
        let enabled = LoginItem.isEnabled
        if enabled != isOn { isOn = enabled }
    }
}
