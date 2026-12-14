import AppKit
import KeyboardShortcuts
import SwiftUI

/// Welcome, permissions, the shortcut and Open at login: the same components as Settings.
struct OnboardingView: View {
    var onDone: () -> Void

    @State private var shortcut = KeyboardShortcuts.getShortcut(for: .togglePause)

    var body: some View {
        VStack(spacing: 0) {
            header

            Form {
                Section(Copy.Permissions.section) {
                    PermissionRows()
                }
                Section(Copy.Onboarding.options) {
                    ShortcutRows(showsRemove: false)
                    OpenAtLoginRow()
                }
            }
            .formStyle(.grouped)
            .labeledContentStyle(.centeredRow)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 16) {
                Label(Copy.Onboarding.nothingLeaves, systemImage: "lock.shield")
                    .foregroundStyle(.secondary)
                Spacer()
                Button(Copy.Onboarding.done, action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 30)
            .padding(.bottom, 20)
        }
        .frame(width: 440)
        .onReceive(NotificationCenter.default.publisher(for: ShortcutModel.shortcutDidChange)) { _ in
            shortcut = KeyboardShortcuts.getShortcut(for: .togglePause)
        }
    }

    private var header: some View {
        HStack(spacing: 20) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(Copy.Onboarding.title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(intro)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 30)
        .padding(.top, 20)
    }

    /// Names the real shortcut, live; without one, the menu bar icon.
    private var intro: String {
        shortcut.map { Copy.Onboarding.intro(shortcut: $0.description) } ?? Copy.Onboarding.introWithoutShortcut
    }
}
