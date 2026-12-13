import AppKit
import KeyboardShortcuts
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Bindable var settings: SettingsStore
    var onDeleteHistory: () -> Void

    @State private var shortcutWords: String?
    @State private var openAtLogin = LoginItem.isEnabled
    @State private var loginItemNeedsApproval = LoginItem.needsApproval
    @State private var loginItemError: String?

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: Binding(get: { openAtLogin }, set: setOpenAtLogin))
                if loginItemNeedsApproval {
                    HStack {
                        Text("macOS needs you to allow Pausa in Login Items.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items", action: LoginItem.openSystemSettings)
                    }
                }
                if let loginItemError {
                    Text(loginItemError)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }

            Section {
                LabeledContent("Open Pausa:") {
                    ShortcutField(name: .togglePause) { shortcut in
                        shortcutWords = shortcut.map { ShortcutText.spelledOut($0) }
                    }
                }
                LabeledContent("Keys:", value: shortcutWords ?? "None — open Pausa from the menu bar icon")
                    .foregroundStyle(.secondary)
                if let holder = SecureInput.currentHolder() {
                    Label(SecureInput.explanation(for: holder), systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Shortcut")
            } footer: {
                Text("Click the shortcut, then press the new keys; there's no need to remove the old one first. It needs at least two of ⌘, ⌃ and ⌥; three rarely clash with other apps. ⌃ is Control, ⇧ is Shift.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Show window thumbnails", isOn: $settings.showThumbnails)
            } header: {
                Text("Thumbnails")
            } footer: {
                Text("Pausa captures thumbnails only when you open it, which makes macOS briefly show its screen-recording indicator. They stay in memory and are never saved. Turn this off to see app icons instead.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                AppRow(bundleID: Bundle.main.bundleIdentifier ?? "", fallbackName: "Pausa", locked: true)
                ForEach(settings.exclusions.bundleIDs, id: \.self) { bundleID in
                    AppRow(bundleID: bundleID, fallbackName: nil, locked: false) {
                        settings.include(bundleID)
                    }
                }
                HStack {
                    addMenu
                    Spacer()
                    Button("Restore Defaults") { settings.restoreDefaults() }
                        .help("Adds back the apps excluded by default. Apps you added stay excluded.")
                }
            } header: {
                Text("Never recorded")
            } footer: {
                Text("Excluded apps are never logged, captured or shown, and excluding an app removes its existing history. Pausa doesn't recognize private browser windows yet: to keep one out, choose Hide This Window on its card, or exclude the browser.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Text("Focus history stays on this Mac, in Application Support › Pausa. Thumbnails are never saved.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Delete All History…", role: .destructive, action: onDeleteHistory)
                }
            } header: {
                Text("History")
            }
        }
        // The grouped form scrolls when the window is shorter than its content.
        .formStyle(.grouped)
        .frame(width: SettingsWindowController.contentWidth)
        .frame(minHeight: SettingsWindowController.minimumContentHeight, maxHeight: .infinity)
        .onAppear(perform: refreshLoginItem)
        // Coming back from System Settings › Login Items.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            refreshLoginItem()
        }
    }

    private func setOpenAtLogin(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            loginItemError = nil
        } catch {
            loginItemError = "Couldn't change this: \(error.localizedDescription)"
        }
        refreshLoginItem()
    }

    private func refreshLoginItem() {
        shortcutWords = ShortcutText.current.map { ShortcutText.spelledOut($0) }
        openAtLogin = LoginItem.isEnabled
        loginItemNeedsApproval = LoginItem.needsApproval
    }

    private var addMenu: some View {
        Menu("Add App") {
            ForEach(runningCandidates, id: \.bundleID) { app in
                Button(app.name) { settings.exclude(app.bundleID) }
            }
            if !runningCandidates.isEmpty { Divider() }
            Button("Choose from Applications…", action: chooseApp)
        }
        .fixedSize()
    }

    private var runningCandidates: [(bundleID: String, name: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let id = app.bundleIdentifier, !settings.exclusions.isExcluded(bundleID: id) else { return nil }
                return (id, app.localizedName ?? id)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "Exclude"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url: url)?.bundleIdentifier { settings.exclude(id) }
        }
    }
}

private struct AppRow: View {
    let bundleID: String
    let fallbackName: String?
    let locked: Bool
    var onRemove: (() -> Void)?

    var body: some View {
        let app = InstalledApp(bundleID: bundleID)
        HStack(spacing: 10) {
            Image(nsImage: app.icon)
                .resizable()
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name ?? fallbackName ?? bundleID)
                Text(locked ? "Always excluded" : bundleID)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if locked {
                Image(systemName: "lock.fill").foregroundStyle(.secondary)
            } else if let onRemove {
                Button("Remove", action: onRemove)
                    .buttonStyle(.borderless)
            }
        }
    }
}

private struct InstalledApp {
    let name: String?
    let icon: NSImage

    init(bundleID: String) {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            icon = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            name = nil
            icon = NSWorkspace.shared.icon(for: .applicationBundle)
        }
    }
}
