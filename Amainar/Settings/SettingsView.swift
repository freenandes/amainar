import SwiftUI

/// The Settings panes, in toolbar order.
enum SettingsPane: String, CaseIterable {
    case general
    case privacy
    case about

    var title: String {
        switch self {
        case .general: Copy.Settings.general
        case .privacy: Copy.Settings.privacy
        case .about: Copy.Settings.about
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .privacy: "hand.raised"
        case .about: "info.square"
        }
    }
}

/// Whether there's any focus history, for the History section's empty state.
@MainActor
@Observable
final class HistoryStatus {
    private(set) var hasHistory = true
    @ObservationIgnored private let check: () async -> Bool

    init(check: @escaping () async -> Bool) {
        self.check = check
    }

    func refresh() async {
        let has = await check()
        if has != hasHistory { hasHistory = has }
    }
}

/// One pane at its full height. The window takes the shown pane's height, up to the screen's; past it, this scrolls.
struct SettingsPaneView: View {
    let pane: SettingsPane
    @Bindable var settings: SettingsStore
    let history: HistoryStatus
    var onDeleteHistory: () -> Void
    var onContentHeight: (CGFloat) -> Void

    var body: some View {
        ScrollView {
            content
                .scrollDisabled(true)
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: ContentHeightKey.self, value: proxy.size.height)
                })
        }
        .scrollBounceBehavior(.basedOnSize)
        .onPreferenceChange(ContentHeightKey.self, perform: onContentHeight)
        .frame(width: SettingsWindowController.contentWidth)
    }

    @ViewBuilder
    private var content: some View {
        switch pane {
        case .general: GeneralPane(settings: settings)
        case .privacy: PrivacyPane(settings: settings, history: history, onDeleteHistory: onDeleteHistory)
        case .about: AboutPane()
        }
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct GeneralPane: View {
    @Bindable var settings: SettingsStore
    var permissions = PermissionStatus.shared

    var body: some View {
        Form {
            Section {
                OpenAtLoginRow()
                CheckForUpdatesRow()
                ToggleRow(
                    title: Copy.General.showThumbnails,
                    caption: canCapture ? Copy.General.thumbnailsCaption : Copy.General.thumbnailsNeedPermission,
                    isOn: Binding(get: { settings.showThumbnails && canCapture }, set: { settings.showThumbnails = $0 })
                )
                .disabled(!canCapture)
            }
            Section(Copy.Shortcut.section) {
                ShortcutRows()
            }
        }
        .formStyle(.grouped)
        .labeledContentStyle(.centeredRow)
    }

    private var canCapture: Bool { permissions.screenRecording == .allowed }
}

struct PrivacyPane: View {
    @Bindable var settings: SettingsStore
    let history: HistoryStatus
    var onDeleteHistory: () -> Void

    var body: some View {
        Form {
            Section(Copy.Permissions.section) {
                PermissionRows()
            }
            Section {
                NeverRecordedList(settings: settings)
            } header: {
                Text(Copy.NeverRecorded.section)
            } footer: {
                HStack(alignment: .top, spacing: 16) {
                    Text(Copy.NeverRecorded.footer)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button(Copy.NeverRecorded.restoreDefaults) { settings.restoreDefaults() }
                }
            }
            Section(Copy.History.section) {
                HistoryRows(settings: settings, history: history, onDelete: onDeleteHistory)
            }
        }
        .formStyle(.grouped)
        .labeledContentStyle(.centeredRow)
    }
}

struct HistoryRows: View {
    @Bindable var settings: SettingsStore
    let history: HistoryStatus
    var onDelete: () -> Void
    var live = LiveRefresh.shared

    var body: some View {
        LabeledContent {
            Button(Copy.History.delete, action: onDelete)
                .disabled(!history.hasHistory)
        } label: {
            RowLabel(title: Copy.History.title, caption: history.hasHistory ? Copy.History.caption : Copy.History.empty)
        }
        .task { await history.refresh() }
        .onChange(of: live.tick) { Task { await history.refresh() } }

        Picker(Copy.History.keep, selection: $settings.historyRetention) {
            ForEach(HistoryRetention.allCases, id: \.self) { retention in
                Text(retention.title).tag(retention)
            }
        }
        .pickerStyle(.menu)
    }
}

extension HistoryRetention {
    var title: String {
        switch self {
        case .oneDay: Copy.History.oneDay
        case .oneWeek: Copy.History.oneWeek
        case .oneMonth: Copy.History.oneMonth
        case .forever: Copy.History.forever
        }
    }
}
