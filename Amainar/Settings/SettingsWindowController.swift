import AppKit
import SwiftUI

/// "Amainar Settings": a standard settings toolbar with General, Privacy and About.
///
/// The title stays "Amainar Settings" whatever the pane: Amainar has no Dock icon and no menu bar menus, so a
/// window called "General" wouldn't say whose it is. The window takes the active pane's height, never more
/// than the screen's (the pane scrolls past that), and reopens on the last pane used.
///
/// Like macOS's own tab view controller, each pane is built once and kept: switching only swaps them, so the
/// new pane is there on the click, and the window animates to its height.
@MainActor
final class SettingsWindowController {
    static let contentWidth: CGFloat = 440
    /// A hidden pane is this tall, so it never shows a scroll bar and is always measured at the full width.
    private static let hiddenPaneHeight: CGFloat = 10_000

    private let settings: SettingsStore
    private let history: HistoryStatus
    /// Deletes for real; called only after the confirmation.
    private let deleteHistory: () async -> Void
    private(set) var window: NSWindow?
    private var hosts: [SettingsPane: NSView] = [:]
    private var hostHeights: [SettingsPane: NSLayoutConstraint] = [:]
    private var contentHeights: [SettingsPane: CGFloat] = [:]
    private var shownPane: SettingsPane?
    private lazy var toolbar = SettingsToolbar(selected: settings.settingsPane) { [weak self] pane in
        guard let self, pane != shownPane else { return }
        settings.settingsPane = pane
        showPane(pane, animate: true)
    }
    private var observers: [NSObjectProtocol] = []

    init(settings: SettingsStore, hasHistory: @escaping () async -> Bool, deleteHistory: @escaping () async -> Void) {
        self.settings = settings
        self.history = HistoryStatus(check: hasHistory)
        self.deleteHistory = deleteHistory
    }

    /// Shows the window on `pane`, or else on the last pane used.
    func show(pane: SettingsPane? = nil) {
        if let pane { settings.settingsPane = pane }
        let window = self.window ?? makeWindow()
        self.window = window
        if window.isVisible {
            showPane(settings.settingsPane, animate: true)
        } else {
            showPane(settings.settingsPane, animate: false)
            window.center()
        }
        Foreground.show(window, name: "Settings")
        LiveRefresh.shared.windowShown(window)
    }

    private func makeWindow() -> NSWindow {
        // No miniaturize or resizable: minimize and zoom stay disabled.
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: Self.contentWidth, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = Copy.Settings.windowTitle
        window.isReleasedWhenClosed = false
        let container = NSView()
        container.clipsToBounds = true
        window.contentView = container

        for pane in SettingsPane.allCases {
            let host = NSHostingView(rootView: SettingsPaneView(
                pane: pane,
                settings: settings,
                history: history,
                onDeleteHistory: { [weak self] in self?.confirmDeleteHistory() },
                onContentHeight: { [weak self] height in self?.contentHeightChanged(height, of: pane) }
            ))
            // Amainar sizes the window itself, from the pane's height.
            host.sizingOptions = []
            host.translatesAutoresizingMaskIntoConstraints = false
            hosts[pane] = host
            // Built and measured now, so even the first switch to it is immediate.
            host.isHidden = true
            hostHeights[pane] = attach(host, to: container)
        }
        container.layoutSubtreeIfNeeded()
        window.toolbar = toolbar.toolbar
        window.toolbarStyle = .preference

        // Moved to a smaller display, or the resolution changed: fit again.
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refit() }
            },
            center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refit() }
            },
        ]
        return window
    }

    /// Pinned to the top at the height `fit` gives it, not to the bottom: while the window animates, the pane
    /// only moves (no layout on every frame), and the window's edge reveals or covers it.
    private func attach(_ host: NSView, to container: NSView) -> NSLayoutConstraint {
        container.addSubview(host)
        let height = host.heightAnchor.constraint(equalToConstant: Self.hiddenPaneHeight)
        NSLayoutConstraint.activate([
            host.topAnchor.constraint(equalTo: container.topAnchor),
            host.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            height,
        ])
        return height
    }

    /// Shows `pane` and fits the window to it. The other panes stay built but hidden: no clicks, keys or
    /// VoiceOver reach it, and a shortcut being recorded there is cancelled.
    private func showPane(_ pane: SettingsPane, animate: Bool) {
        guard let window, let host = hosts[pane] else { return }
        if shownPane != pane {
            if shownPane != nil { NotificationCenter.default.post(name: ShortcutModel.stopRecording, object: nil) }
            host.isHidden = false
            if let shownPane {
                hosts[shownPane]?.isHidden = true
                hostHeights[shownPane]?.constant = Self.hiddenPaneHeight
            }
            shownPane = pane
            toolbar.select(pane)
        }
        fit(window, animate: animate)
    }

    // MARK: - Size

    private func contentHeightChanged(_ height: CGFloat, of pane: SettingsPane) {
        // Compared as `fit` sizes the window, rounded up: any change that crosses a whole point (a move to a
        // display of another scale can make one) would otherwise leave the pane short, with a scroll bar.
        guard height > 0, height.rounded(.up) != contentHeights[pane]?.rounded(.up) else { return }
        contentHeights[pane] = height
        // Only the pane shown sizes the window. Hidden, `show()` fits it before it appears.
        guard pane == shownPane, let window, window.isVisible else { return }
        // Not from inside SwiftUI's update, which would hold the change back until the resize ended.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window, window.isVisible, pane == shownPane else { return }
            fit(window, animate: true)
        }
    }

    private func refit() {
        guard let window, window.isVisible else { return }
        fit(window, animate: false)
    }

    /// As tall as the pane, never taller than the screen's usable area.
    private func fit(_ window: NSWindow, animate: Bool) {
        // Rounded up: a fraction of a point short and the pane would show a scroll bar.
        guard let shownPane, let contentHeight = contentHeights[shownPane]?.rounded(.up), contentHeight > 0,
              let screen = window.screen ?? NSScreen.main else { return }
        let chrome = window.frame.height - window.contentRect(forFrameRect: window.frame).height
        let frame = WindowFit.frame(
            for: window.frame,
            preferredHeight: contentHeight + chrome,
            minimumHeight: chrome,
            within: screen.visibleFrame
        )
        // The pane takes its final height at once; past the screen's, it scrolls.
        hostHeights[shownPane]?.constant = frame.height - chrome
        guard frame != window.frame else { return }
        guard animate, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            window.setFrame(frame, display: true)
            return
        }
        // Through the animator, which doesn't block: `setFrame(_:display:animate:)` would stop everything else
        // (drawing, clicks) until the resize ends. macOS's own resize duration.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = window.animationResizeTime(frame)
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().setFrame(frame, display: true)
        }
    }

    // MARK: - History

    private func confirmDeleteHistory() {
        guard let window else { return }
        let alert = Confirmation.destructiveAlert(
            message: Copy.History.alertTitle,
            informative: Copy.History.alertMessage,
            action: Copy.History.alertDelete
        )
        Confirmation.present(alert, on: window) { [weak self] confirmed in
            guard confirmed, let self else { return }
            Task {
                await self.deleteHistory()
                await self.history.refresh()
            }
        }
    }
}

/// The Settings toolbar: one selectable item per pane.
@MainActor
final class SettingsToolbar: NSObject, NSToolbarDelegate {
    let toolbar = NSToolbar(identifier: "AmainarSettings")
    private let onSelect: (SettingsPane) -> Void

    init(selected: SettingsPane, onSelect: @escaping (SettingsPane) -> Void) {
        self.onSelect = onSelect
        super.init()
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        select(selected)
    }

    func select(_ pane: SettingsPane) {
        toolbar.selectedItemIdentifier = NSToolbarItem.Identifier(pane.rawValue)
    }

    nonisolated func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsPane.allCases.map { NSToolbarItem.Identifier($0.rawValue) }
    }

    nonisolated func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    nonisolated func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    nonisolated func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        MainActor.assumeIsolated {
            guard let pane = SettingsPane(rawValue: itemIdentifier.rawValue) else { return nil }
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = pane.title
            item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.title)
            item.target = self
            item.action = #selector(selectPane(_:))
            return item
        }
    }

    @objc private func selectPane(_ sender: NSToolbarItem) {
        guard let pane = SettingsPane(rawValue: sender.itemIdentifier.rawValue) else { return }
        onSelect(pane)
    }
}
