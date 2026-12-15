import AppKit

/// Menu bar icon. Left-click pauses; right-click (or ⌃/⌥-click) shows the menu.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    struct Actions {
        var pause: () -> Void
        var settings: () -> Void
        var permissions: () -> Void
    }

    private let statusItem: NSStatusItem
    private let actions: Actions

    init(actions: Actions) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.actions = actions
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "pause.circle", accessibilityDescription: "Amainar")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Amainar — click to pause, right-click for options"
            button.target = self
            button.action = #selector(buttonClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func buttonClicked() {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
            || event?.modifierFlags.contains(.option) == true
        if wantsMenu {
            showMenu()
        } else {
            actions.pause()
        }
    }

    private func showMenu() {
        let menu = makeMenu()
        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        // Detach on the next turn so the chosen item's action still fires.
        DispatchQueue.main.async { [weak self] in
            self?.statusItem.menu = nil
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()

        if let holder = SecureInput.currentHolder() {
            let warning = NSMenuItem(title: "Shortcut may be blocked by \(holder.name)…", action: #selector(secureInputItem), keyEquivalent: "")
            warning.target = self
            warning.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
            menu.addItem(warning)
            menu.addItem(.separator())
        }

        let pause = NSMenuItem(title: "Pause", action: #selector(pauseItem), keyEquivalent: "")
        pause.target = self
        if let shortcut = GlobalShortcut.current() {
            pause.keyEquivalent = ShortcutText.keyEquivalent(shortcut)
            pause.keyEquivalentModifierMask = shortcut.modifierFlags
            // Already the character the current keyboard layout types.
            pause.allowsAutomaticKeyEquivalentLocalization = false
        }
        menu.addItem(pause)

        menu.addItem(.separator())

        let settings = NSMenuItem(title: "Settings…", action: #selector(settingsItem), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        let permissions = NSMenuItem(title: "Permissions…", action: #selector(permissionsItem), keyEquivalent: "")
        permissions.target = self
        menu.addItem(permissions)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Amainar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        return menu
    }

    @objc private func pauseItem() { actions.pause() }

    @objc private func secureInputItem() {
        guard let holder = SecureInput.currentHolder() else { return }
        let alert = NSAlert()
        alert.messageText = "Secure keyboard input is on"
        alert.informativeText = SecureInput.explanation(for: holder)
        alert.addButton(withTitle: "OK")
        Foreground.runModal(alert)
    }
    @objc private func settingsItem() { actions.settings() }
    @objc private func permissionsItem() { actions.permissions() }
}
