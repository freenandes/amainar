import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The two Settings panes. Two on purpose: don't add a third.
enum SettingsPane: String, CaseIterable {
    case general
    case privacy

    var title: String {
        switch self {
        case .general: Copy.Settings.general
        case .privacy: Copy.Settings.privacy
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .privacy: "hand.raised"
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
    }
}

/// The apps Pausa never records, with + and − below, like Login Items in System Settings.
/// Only apps installed on this Mac are listed; Pausa itself is always excluded and isn't.
struct NeverRecordedList: View {
    @Bindable var settings: SettingsStore
    @State private var selection: String?

    init(settings: SettingsStore, selection: String? = nil) {
        self.settings = settings
        _selection = State(initialValue: selection)
    }

    /// Every row is this tall, so the list can be exactly as tall as its rows (it doesn't scroll).
    static let rowHeight: CGFloat = 32

    var body: some View {
        let apps = listedApps
        List(selection: $selection) {
            ForEach(apps) { app in
                Label {
                    Text(app.name)
                } icon: {
                    Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
                }
                .tag(app.bundleID)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .environment(\.defaultMinListRowHeight, Self.rowHeight)
        .frame(height: CGFloat(max(apps.count, 1)) * Self.rowHeight)
        .onDeleteCommand(perform: removeSelected)
        .accessibilityLabel(Copy.NeverRecorded.section)

        HStack(spacing: 4) {
            addMenu
            Divider().frame(height: 14)
            Button(action: removeSelected) {
                Image(systemName: "minus").frame(width: 16, height: 16)
            }
            .buttonStyle(.borderless)
            .disabled(selection == nil)
            .help(Copy.NeverRecorded.remove)
            .accessibilityLabel(Copy.NeverRecorded.remove)
            Spacer()
        }
    }

    private func removeSelected() {
        guard let selection else { return }
        settings.include(selection)
        self.selection = nil
    }

    private var listedApps: [InstalledApp] {
        let own = Bundle.main.bundleIdentifier?.lowercased()
        return settings.exclusions.bundleIDs
            .filter { $0.lowercased() != own }
            .compactMap(InstalledApp.init(bundleID:))
    }

    private var addMenu: some View {
        Menu {
            ForEach(runningCandidates, id: \.bundleID) { app in
                Button {
                    settings.exclude(app.bundleID)
                } label: {
                    Label { Text(app.name) } icon: { Image(nsImage: app.menuIcon) }
                }
            }
            if !runningCandidates.isEmpty { Divider() }
            Button(Copy.NeverRecorded.chooseOther, action: chooseApp)
        } label: {
            Image(systemName: "plus").frame(width: 16, height: 16)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Copy.NeverRecorded.add)
        .accessibilityLabel(Copy.NeverRecorded.add)
    }

    /// Apps running now that aren't in the list yet.
    private var runningCandidates: [InstalledApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { running -> InstalledApp? in
                guard let id = running.bundleIdentifier, !settings.exclusions.isExcluded(bundleID: id) else { return nil }
                return InstalledApp(running: running, bundleID: id)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = Copy.NeverRecorded.choosePrompt
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url: url)?.bundleIdentifier { settings.exclude(id) }
        }
    }
}

/// An app's display name and icon.
struct InstalledApp: Identifiable {
    let bundleID: String
    let name: String
    let icon: NSImage
    var id: String { bundleID }

    /// Nil when the app isn't installed on this Mac.
    init?(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        self.bundleID = bundleID
        name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        icon = NSWorkspace.shared.icon(forFile: url.path)
    }

    init(running: NSRunningApplication, bundleID: String) {
        self.bundleID = bundleID
        name = running.localizedName ?? bundleID
        icon = running.icon ?? NSWorkspace.shared.icon(for: .applicationBundle)
    }

    /// The icon at menu size.
    var menuIcon: NSImage {
        let small = (icon.copy() as? NSImage) ?? icon
        small.size = NSSize(width: 16, height: 16)
        return small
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
