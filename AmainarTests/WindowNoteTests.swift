import AppKit
import Testing
@testable import Amainar

@MainActor
struct WindowNoteTests {
    let frame = CGRect(x: 100, y: 80, width: 1200, height: 800)
    let elsewhere = CGRect(x: 900, y: 500, width: 700, height: 500)
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func window(
        _ title: String, app: String = "Claude", pid: pid_t = 1, file: String? = nil, frame: CGRect? = nil, id: UUID = UUID()
    ) -> CatalogWindow {
        CatalogWindow(
            id: id, element: nil, pid: pid, bundleID: "com.example.\(app)", appName: app, appIcon: nil, title: title,
            document: file.map { "file://\($0)" }, frame: frame ?? self.frame, isMinimized: false, isAppHidden: false,
            isOnOtherDesktop: false
        )
    }

    /// Which of `after` gets the note written on the first of `before`, once Amainar has saved and read it back if
    /// `amainarRestarted`.
    func found(_ before: [CatalogWindow], _ after: [CatalogWindow], amainarRestarted: Bool = false) throws -> Int? {
        var note = WindowNote(text: "Reply to Ana", on: before[0], among: before, now: t0)
        if amainarRestarted { note = try JSONDecoder().decode(WindowNote.self, from: JSONEncoder().encode(note)) }
        let id = WindowNote.follow([note], to: after, now: t0 + 60).first?.windowID
        return after.firstIndex { $0.id == id }
    }

    @Test func survivesTheAppRestarting() throws {
        // Claude updates itself: a new process and window, with the same title.
        #expect(try found([window("Claude")], [window("Claude", pid: 2, frame: elsewhere)]) == 0)
        // The title changed, but the app puts its windows back where they were.
        let slack = [window("general", app: "Slack"), window("Huddle", app: "Slack", frame: elsewhere)]
        #expect(try found(slack, [window("Huddle", app: "Slack", pid: 2, frame: elsewhere), window("random", app: "Slack", pid: 2)]) == 1)
        // Another title, on another display: it's still the app's only window.
        #expect(try found([window("Song A", app: "Music")], [window("Song B", app: "Music", pid: 2, frame: elsewhere)]) == 0)
    }

    @Test func survivesAmainarRestarting() throws {
        let before = [window("Downloads", app: "Finder"), window("Desktop", app: "Finder")]
        let after = [window("Desktop", app: "Finder"), window("Downloads", app: "Finder")]
        #expect(try found(before, after, amainarRestarted: true) == 1)
    }

    @Test func theFileBeatsTheTitleAndTheTitleBeatsThePlace() throws {
        let before = [window("Notes", app: "TextEdit", file: "/a/notes.txt")]
        #expect(try found(before, [
            window("Notes", app: "TextEdit", pid: 2, file: "/b/notes.txt"),
            window("Notes — Edited", app: "TextEdit", pid: 2, file: "/a/notes.txt", frame: elsewhere),
        ]) == 1)
        #expect(try found([window("Inbox")], [window("Sent", pid: 2), window("Inbox", pid: 2, frame: elsewhere)]) == 1)
    }

    @Test func titlesMatchDespiteCountsAndWhatChromiumAdds() throws {
        let before = [window("Inbox (3) - Gmail - Google Chrome – Work", app: "Google Chrome"), window("Other", app: "Google Chrome")]
        let after = [window("Other", app: "Google Chrome", pid: 2), window("Inbox (1,204) - Gmail", app: "Google Chrome", pid: 2, frame: elsewhere)]
        #expect(try found(before, after) == 1)
    }

    @Test func aClosedWindowsNoteDoesntJumpToAnother() throws {
        let other = window("Desktop", app: "Finder", frame: elsewhere)
        let twin = window("Downloads", app: "Finder")
        let closed = [window("Downloads", app: "Finder"), other, twin]
        // The app kept running: its other windows were there all along, even one with the same title.
        #expect(try found(closed, [other, twin]) == nil)
        // Nor to a new one in the same place, even once the app restarts.
        let new = window("Documents", app: "Finder")
        let waiting = WindowNote.follow([WindowNote(text: "Sort", on: closed[0], among: closed, now: t0)], to: [other, new], now: t0 + 60)
        #expect(waiting.first?.windowID == closed[0].id)
        let restarted = [window("Documents", app: "Finder", pid: 2)]
        #expect(WindowNote.follow(waiting, to: restarted, now: t0 + 120).first?.windowID == closed[0].id)
        // But it's back when that window is.
        let reopened = window("Downloads", app: "Finder", pid: 2, frame: elsewhere)
        #expect(WindowNote.follow(waiting, to: restarted + [reopened], now: t0 + 120).first?.windowID == reopened.id)
    }

    @Test func anotherAppOrDocumentIsntTheWindow() throws {
        #expect(try found([window("Claude")], [window("Claude", app: "Firefox", pid: 2)]) == nil)
        #expect(try found(
            [window("invoice.pdf", app: "Preview", file: "/invoice.pdf")],
            [window("tickets.pdf", app: "Preview", pid: 2, file: "/tickets.pdf", frame: elsewhere)]
        ) == nil)
    }

    @Test func notesOfTheSameTitleGoToTheNearestWindowEach() {
        let before = [window("Claude"), window("Claude", frame: elsewhere)]
        let notes = [("left", 0), ("right", 1)].map { WindowNote(text: $0.0, on: before[$0.1], among: before, now: t0) }
        let after = [window("Claude", pid: 2, frame: elsewhere.offsetBy(dx: 5, dy: 0)), window("Claude", pid: 2)]
        #expect(WindowNote.follow(notes, to: after, now: t0).map(\.windowID) == [after[1].id, after[0].id])
    }

    @Test func aNoteWaitsAMonthForItsWindow() {
        let open = window("Claude")
        let note = WindowNote(text: "Reply", on: open, among: [open], now: t0)
        #expect(WindowNote.follow([note], to: [], now: t0 + WindowNote.patience - 1).count == 1)
        #expect(WindowNote.follow([note], to: [], now: t0 + WindowNote.patience).isEmpty)
        // Never while its window is open, however long since you opened the view.
        #expect(WindowNote.follow([note], to: [open], now: t0 + WindowNote.patience * 3).count == 1)
    }

    @Test func finishedNotesAreTrimmedAndLimited() {
        #expect(WindowNote.finished("  Reply to Ana\n") == "Reply to Ana")
        #expect(WindowNote.finished(" \n ") == nil)
        #expect(WindowNote.finished(nil) == nil)
        #expect(WindowNote.finished(String(repeating: "é", count: 300))?.count == WindowNote.maxLength)
    }

    /// What doesn't fit is taken back before the caret, so what follows it isn't lost.
    @Test func theFieldTakesNoMoreThanFits() {
        let field = NSTextView()
        field.string = "abcdef"
        field.setSelectedRange(NSRange(location: 2, length: 0))
        field.insertText("12👩‍👩‍👧4", replacementRange: field.selectedRange())
        field.trim(to: 8)
        #expect(field.string == "ab12cdef")
        #expect(field.selectedRange() == NSRange(location: 4, length: 0))
        field.trim(to: 8)
        #expect(field.string == "ab12cdef")
    }

    // MARK: - On disk

    @Test func notesAreSavedWithoutTitlesOrFiles() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "AmainarTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "notes.json")
        let secret = window("Secret plan", app: "Notes", file: "/Users/me/secret.txt")
        let other = window("Claude")
        let store = NoteStore(fileURL: url)
        store.write("Reply to Ana", on: secret, among: [secret, other])
        store.write("Ask again", on: other, among: [secret, other])
        #expect(store.texts == [secret.id: "Reply to Ana", other.id: "Ask again"])
        store.write(nil, on: other, among: [secret, other])
        #expect(store.texts == [secret.id: "Reply to Ana"])
        store.queue.sync {}

        let saved = try String(contentsOf: url, encoding: .utf8)
        #expect(saved.contains("Reply to Ana"))
        for gone in ["Secret", "secret", "/Users", secret.id.uuidString] { #expect(!saved.contains(gone)) }

        // Amainar restarts: the window has another ID, and the note finds it.
        let reopened = window("Secret plan", app: "Notes", file: "/Users/me/secret.txt")
        let next = NoteStore(fileURL: url)
        #expect(next.texts.isEmpty)
        next.follow([reopened, other])
        #expect(next.texts == [reopened.id: "Reply to Ana"])

        next.forget(bundleID: "com.example.NOTES")
        #expect(next.texts.isEmpty)
        next.queue.sync {}
        #expect(try String(contentsOf: url, encoding: .utf8) == "[]")
    }
}
