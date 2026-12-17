import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The apps (and incognito windows) Amainar never records, with + and − below, like Login Items in System Settings.
/// Only apps installed on this Mac are listed; Amainar itself is always excluded and isn't.
struct NeverRecordedList: View {
    @Bindable var settings: SettingsStore
    @State private var selection: String?

    init(settings: SettingsStore, selection: String? = nil) {
        self.settings = settings
        _selection = State(initialValue: selection)
    }

    /// Every row is this tall, so the list can be exactly as tall as its rows (it doesn't scroll).
    static let rowHeight: CGFloat = 32
    /// The row for incognito windows (Restore Defaults puts it back). Not a bundle ID: those have no spaces.
    private static let incognitoTag = "incognito windows"

    var body: some View {
        let apps = listedApps
        let rows = apps.count + (settings.excludesPrivateWindows ? 1 : 0)
        List(selection: $selection) {
            if settings.excludesPrivateWindows {
                Label(Copy.NeverRecorded.incognitoWindows, systemImage: "eye.slash")
                    .help(Copy.NeverRecorded.incognitoWindowsHelp)
                    .tag(Self.incognitoTag)
            }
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
        .frame(height: CGFloat(max(rows, 1)) * Self.rowHeight)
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
        if selection == Self.incognitoTag { settings.excludesPrivateWindows = false } else { settings.include(selection) }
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
            if !runningCandidates.isEmpty {
                Section(Copy.NeverRecorded.openApps) {
                    ForEach(runningCandidates, id: \.bundleID) { app in
                        Button {
                            settings.exclude(app.bundleID)
                        } label: {
                            Label { Text(app.name) } icon: { Image(nsImage: app.icon.menuIcon) }
                        }
                    }
                }
                Divider()
            }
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
}
