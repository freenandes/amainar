import Foundation

/// The notes you wrote on cards, in `~/Library/Application Support/Amainar/notes.json`.
@MainActor
final class NoteStore {
    private let fileURL: URL
    private var notes: [WindowNote] {
        didSet { if notes != oldValue { save() } }
    }
    /// One write at a time, in order. Quitting waits for it.
    let queue = DispatchQueue(label: "dev.amainar.Amainar.notes", qos: .utility)

    init(fileURL: URL = FocusLogStore.defaultURL.deletingLastPathComponent().appending(path: "notes.json")) {
        self.fileURL = fileURL
        notes = (try? JSONDecoder().decode([WindowNote].self, from: Data(contentsOf: fileURL))) ?? []
    }

    /// By window, as last seen: windows that have closed since are in it too.
    var texts: [UUID: String] {
        Dictionary(notes.compactMap { note in note.windowID.map { ($0, note.text) } }, uniquingKeysWith: { first, _ in first })
    }

    func write(_ text: String?, on window: CatalogWindow, among windows: [CatalogWindow]) {
        let note = text.map { WindowNote(text: $0, on: window, among: windows) }
        notes = notes.filter { $0.windowID != window.id } + [note].compactMap { $0 }
    }

    /// Finds the windows of the notes written before their app or Amainar restarted. Takes every open window: with one
    /// missing, another could pass for it.
    func follow(_ windows: [CatalogWindow]) {
        notes = WindowNote.follow(notes, to: windows)
    }

    func forget(bundleID: String) {
        notes.removeAll { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    private func save() {
        queue.async { [notes, fileURL] in
            do {
                try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(notes).write(to: fileURL, options: .atomic)
            } catch {
                Log.overlay.error("could not save the notes: \(error.localizedDescription, privacy: .private)")
            }
        }
    }
}
