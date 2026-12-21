import AppKit

/// Menu bar icon. Left-click shows open windows; right-click (or ⌃/⌥-click) shows the menu. While Accessibility is
/// missing, or a new version is out (`UpdateCheck`), a dot on the icon, its tooltip and a menu item say so.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    struct Actions {
        var pause: () -> Void
        var settings: () -> Void
    }

    private let statusItem: NSStatusItem
    private let actions: Actions
    private let icon = NSImage(named: "MenuBarIcon")
    private lazy var iconNeedingAccessibility = icon.map { Self.withDot($0) }
    private lazy var iconWithUpdate = icon.map { Self.withDot($0) }
    /// Accessibility Needed… while the menu is open.
    private weak var accessibilityItem: NSMenuItem?

    init(actions: Actions) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.actions = actions
        super.init()

        icon?.accessibilityDescription = Copy.MenuBar.name
        iconNeedingAccessibility?.accessibilityDescription = Copy.MenuBar.nameNeedingAccessibility
        iconWithUpdate?.accessibilityDescription = Copy.Updates.iconName
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(buttonClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        observeStatus()
    }

    /// One dot for both: Accessibility comes first, since Amainar can't work without it.
    private func observeStatus() {
        withObservationTracking {
            let newVersion = UpdateCheck.shared.newVersion
            let (image, toolTip) = if PermissionStatus.shared.accessibility != .allowed {
                (iconNeedingAccessibility, Copy.MenuBar.tooltipNeedingAccessibility)
            } else if let newVersion {
                (iconWithUpdate, Copy.Updates.tooltip(newVersion))
            } else {
                (icon, Copy.MenuBar.tooltip)
            }
            statusItem.button?.image = image
            statusItem.button?.toolTip = toolTip
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeStatus() }
        }
    }

    /// The icon with a dot at its top right, set apart by a thin transparent ring so it reads at menu bar size.
    /// Still a template image: monochrome, like every other menu bar icon.
    private static func withDot(_ icon: NSImage) -> NSImage {
        let image = NSImage(size: icon.size, flipped: false) { rect in
            let diameter = rect.width / 3
            let dot = NSRect(x: rect.maxX - diameter, y: rect.maxY - diameter, width: diameter, height: diameter)
            let outsideRing = NSBezierPath(rect: rect)
            outsideRing.appendOval(in: dot.insetBy(dx: -rect.width / 12, dy: -rect.width / 12))
            outsideRing.windingRule = .evenOdd
            NSGraphicsContext.saveGraphicsState()
            outsideRing.addClip()
            icon.draw(in: rect)
            NSGraphicsContext.restoreGraphicsState()
            NSColor.black.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
        image.isTemplate = true
        return image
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

    /// The warning is yellow, as in System Settings, but takes the title's color while highlighted: the highlight
    /// is the accent color, which may be yellow too.
    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        guard let accessibilityItem, #available(macOS 26, *) else { return }
        accessibilityItem.image = Self.warning(colored: accessibilityItem !== item)
    }

    private static func warning(colored: Bool) -> NSImage? {
        let image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
        return colored ? image?.withSymbolConfiguration(.init(paletteColors: [.systemYellow])) : image
    }

    /// Built each time it opens, so it shows the shortcut and the permission as they are now.
    private func makeMenu() -> NSMenu {
        let menu = NSMenu()

        if let holder = SecureInput.currentHolder() {
            menu.addItem(item(Copy.MenuBar.shortcutBlocked(by: holder.name), #selector(secureInputItem), symbol: "exclamationmark.triangle"))
            menu.addItem(.separator())
        }

        let showOpenWindows = item(Copy.MenuBar.showOpenWindows, #selector(pauseItem), symbol: "rectangle.grid.3x3")
        if let shortcut = GlobalShortcut.current() {
            showOpenWindows.keyEquivalent = ShortcutText.keyEquivalent(shortcut)
            showOpenWindows.keyEquivalentModifierMask = shortcut.modifierFlags
            // Already the character the current keyboard layout types.
            showOpenWindows.allowsAutomaticKeyEquivalentLocalization = false
        }
        menu.addItem(showOpenWindows)

        menu.addItem(.separator())

        PermissionStatus.shared.refreshAccessibility()
        if PermissionStatus.shared.accessibility != .allowed {
            // Without Accessibility, showing open windows sets Amainar up instead.
            let accessibility = item(Copy.MenuBar.accessibilityNeeded, #selector(pauseItem))
            if #available(macOS 26, *) { accessibility.image = Self.warning(colored: true) }
            accessibilityItem = accessibility
            menu.addItem(accessibility)
        }
        if let newVersion = UpdateCheck.shared.newVersion {
            menu.addItem(item(Copy.Updates.menuItem(newVersion), #selector(updateItem), symbol: "arrow.down.circle"))
        }
        menu.addItem(item(Copy.MenuBar.settings, #selector(settingsItem), symbol: "gear", key: ","))

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: Copy.MenuBar.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        return menu
    }

    private func item(_ title: String, _ action: Selector, symbol: String? = nil, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        // Before macOS 26, menus don't line up the titles of items without an image with those that have one.
        // From macOS 27 AppKit decides whether to show them, as in system menus: typically not.
        if #available(macOS 26, *), let symbol {
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        return item
    }

    @objc private func pauseItem() { actions.pause() }
    @objc private func updateItem() { NSWorkspace.shared.open(AboutLinks.latestRelease) }

    @objc private func secureInputItem() {
        guard let holder = SecureInput.currentHolder() else { return }
        let alert = NSAlert()
        alert.messageText = Copy.SecureInput.title
        alert.informativeText = SecureInput.explanation(for: holder)
        alert.addButton(withTitle: Copy.SecureInput.ok)
        Foreground.runModal(alert)
    }
    @objc private func settingsItem() { actions.settings() }
}
