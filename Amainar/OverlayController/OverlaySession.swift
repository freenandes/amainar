@preconcurrency import ScreenCaptureKit
import SwiftUI

/// One opening of the bird's-eye view: its cards, filled in as ScreenCaptureKit answers, and what each card's
/// menu and the header's hidden-windows menu do. It ends when the view closes.
@MainActor
final class OverlaySession {
    let model: OverlayModel
    private let tracker: ActivityTracker
    private let catalog: WindowCatalog
    private let thumbnails: Thumbnails
    private let settings: SettingsStore
    private let notes: NoteStore
    private let snapshot: CatalogSnapshot
    private var shownWindows: [UUID: CatalogWindow]
    /// Windows hidden from their card, listed in the view's header.
    private var hiddenWindows: [UUID: CatalogWindow]
    /// Hidden while the view is open. Their history goes when it closes, so showing one again right away loses nothing.
    private var newlyHidden: Set<UUID> = []
    /// What ScreenCaptureKit listed when the view opened, to capture a window shown again.
    private var screenCaptureContent: SCShareableContent?
    private var detailsTask: Task<Void, Never>?

    init(tracker: ActivityTracker, catalog: WindowCatalog, thumbnails: Thumbnails, settings: SettingsStore, notes: NoteStore) {
        self.tracker = tracker
        self.catalog = catalog
        self.thumbnails = thumbnails
        self.settings = settings
        self.notes = notes
        let windowsInFocus = tracker.windowsInFocus
        Log.overlay.notice("windows in focus: \(windowsInFocus.count, privacy: .public)")
        let snapshot = catalog.snapshot()
        self.snapshot = snapshot
        thumbnails.retainOnly(catalog.registry.knownIDs.subtracting(catalog.registry.hiddenIDs))
        if !settings.showThumbnails { thumbnails.removeAll() }
        let focus = tracker.focusSummary()

        shownWindows = Dictionary(uniqueKeysWithValues: snapshot.windows.map { ($0.id, $0) })
        hiddenWindows = Dictionary(uniqueKeysWithValues: snapshot.hidden.map { ($0.id, $0) })
        model = OverlayModel(
            cards: snapshot.windows.map { WindowCard(window: $0, focus: focus[$0.id]) },
            thumbnails: thumbnails.cachedImages(for: snapshot.windows.map(\.id)),
            notice: settings.showThumbnails && !thumbnails.hasPermission ? .thumbnailsOff : nil,
            hiddenCards: snapshot.hidden.map { WindowCard(window: $0, focus: nil) },
            order: settings.windowOrder,
            windowsInFocus: windowsInFocus,
            hasAccessibility: Permissions.hasAccessibility,
            screenRecording: Permissions.screenRecordingState
        )
        model.onOrderChange = { [settings] in settings.windowOrder = $0 }
        model.notes = notes.texts
        model.onNoteChange = { [weak self] id, text in
            guard let self, let window = shownWindows[id] else { return }
            notes.write(text, on: window, among: openWindows)
        }
        detailsTask = Task { [weak self] in await self?.loadScreenCaptureDetails() }
    }

    func shownWindow(_ id: UUID) -> CatalogWindow? {
        shownWindows[id]
    }

    /// The view closed: nothing more arrives, the note you were writing is saved, and the windows hidden meanwhile
    /// lose their history.
    func end() {
        detailsTask?.cancel()
        model.editedNote = nil
        shownWindows = [:]
        let forgotten = newlyHidden
        Task { [tracker] in for id in forgotten { await tracker.history.forget(windowID: id) } }
    }

    /// Second pass, once ScreenCaptureKit answers: windows on desktops not visited since launch,
    /// then thumbnails as they arrive.
    private func loadScreenCaptureDetails() async {
        guard let content = await thumbnails.shareableContent(), !Task.isCancelled else {
            // Without the permission, these are all the windows there will be.
            if !Task.isCancelled, !thumbnails.hasPermission { findNotes() }
            return
        }
        screenCaptureContent = content

        let resolved = Thumbnails.resolve(
            snapshot.windows.map(\.matcherWindow), hidden: snapshot.hidden.map(\.matcherWindow),
            hiddenWindowIDs: catalog.registry.hiddenScreenCaptureWindows, in: content
        )
        let screenCaptureOnly = catalog.screenCaptureOnlyWindows(in: content, claimed: resolved.claimed)
        for window in screenCaptureOnly.hidden {
            hiddenWindows[window.id] = window
            model.hiddenCards.append(WindowCard(window: window, focus: nil))
        }
        let extras = screenCaptureOnly.shown
        if !extras.isEmpty {
            for window in extras { shownWindows[window.id] = window }
            withAnimation(.easeOut(duration: 0.2)) { model.addCards(extras.map { WindowCard(window: $0, focus: nil) }) }
            model.thumbnails.merge(thumbnails.cachedImages(for: extras.map(\.id))) { current, _ in current }
        }
        findNotes()

        guard settings.showThumbnails, !Task.isCancelled else { return }
        var targets = resolved.targets
        for window in extras {
            targets[window.id] = content.windows.first { $0.windowID == window.screenCaptureWindowID }
        }
        await capture(targets)
    }

    private var openWindows: [CatalogWindow] { Array(shownWindows.values) + hiddenWindows.values }

    /// Shows the notes written before their app or Amainar restarted.
    private func findNotes() {
        notes.follow(openWindows)
        withAnimation(.easeOut(duration: 0.2)) { model.notes.merge(notes.texts) { current, _ in current } }
    }

    private func capture(_ targets: [UUID: SCWindow]) async {
        await thumbnails.capture(targets) { [weak self] id, image in
            // A card hidden or excluded while its thumbnail was on the way stays gone.
            guard let self, shownWindows[id] != nil else { return }
            model.thumbnails[id] = image
        }
    }

    // MARK: - Card actions

    /// The card's window leaves the view and stays out until it closes or you show it again from the header:
    /// Amainar stops recording it and, once the view closes, forgets its focus time. Amainar doesn't recognize private
    /// browser windows, so this is how you keep one out.
    func hideWindow(_ id: UUID) {
        model.editedNote = nil
        guard let window = shownWindows.removeValue(forKey: id) else { return }
        catalog.registry.hide(window)
        hiddenWindows[id] = window
        newlyHidden.insert(id)
        model.hideCard(id)
        thumbnails.remove(id)
        Log.overlay.notice("window hidden from its card")
    }

    /// Same as excluding the app in Settings: it's never recorded, captured or shown again, and its history goes.
    func excludeApp(ofWindow id: UUID) {
        model.editedNote = nil
        guard let bundleID = shownWindows[id]?.bundleID, !bundleID.isEmpty else { return }
        settings.exclude(bundleID)
        for removed in model.removeCards(ofApp: bundleID) {
            shownWindows[removed] = nil
            hiddenWindows[removed] = nil
        }
        Log.overlay.notice("app excluded from its card")
    }

    /// Puts a hidden window's card back; Amainar records it again from now on.
    func showHiddenWindow(_ id: UUID) {
        guard let window = hiddenWindows.removeValue(forKey: id) else { return }
        catalog.registry.unhide(window)
        newlyHidden.remove(id)
        shownWindows[id] = window
        model.showHiddenCard(id)
        captureThumbnail(of: window)
        Log.overlay.notice("hidden window shown again")
    }

    func showAllHiddenWindows() {
        for id in model.hiddenCards.map(\.id) { showHiddenWindow(id) }
    }

    /// A card shown again has no thumbnail yet: capture it, as the others were when the view opened.
    private func captureThumbnail(of window: CatalogWindow) {
        guard settings.showThumbnails, let content = screenCaptureContent else { return }
        let target: SCWindow?
        if window.element == nil {
            target = content.windows.first { $0.windowID == window.screenCaptureWindowID }
        } else {
            target = Thumbnails.resolve(
                shownWindows.values.filter { $0.element != nil }.map(\.matcherWindow),
                hidden: hiddenWindows.values.filter { $0.element != nil }.map(\.matcherWindow),
                hiddenWindowIDs: catalog.registry.hiddenScreenCaptureWindows, in: content
            ).targets[window.id]
        }
        guard let target else { return }
        Task { [weak self] in await self?.capture([window.id: target]) }
    }
}
