import Combine
import KeyboardShortcuts
import SwiftUI

struct OnboardingView: View {
    var onDone: () -> Void

    @State private var hasAccessibility = Permissions.hasAccessibility
    @State private var hasScreenRecording = Permissions.hasScreenRecording
    @AppStorage("requestedAccessibility") private var requestedAccessibility = false
    @AppStorage("requestedScreenRecording") private var requestedScreenRecording = false

    private let poll = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "pause.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Welcome to Pausa")
                        .font(.title2.weight(.semibold))
                    Text("Lost the thread? Press \(shortcut) and Pausa shows every open window, with how long you spent in each and the last one you were in on each desktop set apart.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text("Pausa needs two permissions:")
                .font(.headline)

            PermissionRow(
                symbol: "accessibility",
                title: "Accessibility",
                reason: "To know which window you're working in and what it's called, and to bring a window back to the front when you click it.",
                isGranted: hasAccessibility,
                action: grantAccessibility
            )
            PermissionRow(
                symbol: "rectangle.dashed.badge.record",
                title: "Screen Recording",
                reason: "To show a thumbnail of each window. Thumbnails stay in memory and are never saved or sent anywhere. Optional: without it, cards show no preview.",
                isGranted: hasScreenRecording,
                action: grantScreenRecording
            )

            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Image(systemName: "keyboard")
                    .font(.title2)
                    .frame(width: 28)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Shortcut").font(.body.weight(.medium))
                    Text("Press it anywhere to open Pausa. To change it, click the shortcut, then press the new keys.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                ShortcutField(name: .togglePause)
                    .frame(maxWidth: 260)
            }

            if requestedScreenRecording && !hasScreenRecording {
                HStack {
                    Text("Already allowed Screen Recording? It takes effect once Pausa reopens.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reopen Pausa", action: Permissions.relaunch)
                }
            }

            Divider()

            HStack {
                Label("Nothing leaves this Mac.", systemImage: "lock.shield")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(hasAccessibility ? "Done" : "Later", action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 540)
        .onReceive(poll) { _ in
            hasAccessibility = Permissions.hasAccessibility
            hasScreenRecording = Permissions.hasScreenRecording
        }
    }

    private var shortcut: String {
        ShortcutText.current.map { ShortcutText.symbolsAndWords($0) } ?? "your shortcut"
    }

    private func grantAccessibility() {
        if requestedAccessibility {
            Permissions.openSystemSettings(.accessibility)
        } else {
            requestedAccessibility = true
            Permissions.requestAccessibility()
        }
    }

    private func grantScreenRecording() {
        if requestedScreenRecording {
            Permissions.openSystemSettings(.screenRecording)
        } else {
            requestedScreenRecording = true
            Permissions.requestScreenRecording()
        }
    }
}

private struct PermissionRow: View {
    let symbol: String
    let title: String
    let reason: String
    let isGranted: Bool
    var action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .frame(width: 28)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(.medium))
                Text(reason)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if isGranted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .labelStyle(.titleAndIcon)
            } else {
                Button("Allow…", action: action)
            }
        }
    }
}
