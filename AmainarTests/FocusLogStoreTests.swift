import Foundation
import Testing
@testable import Amainar

struct FocusLogStoreTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "AmainarTests-\(UUID().uuidString)")
    var url: URL { directory.appending(path: "focus-log.jsonl") }

    func interval(bundleID: String = "com.example", start: TimeInterval = 0) -> FocusInterval {
        FocusInterval(windowID: UUID(), bundleID: bundleID, start: Date(timeIntervalSince1970: start.rounded()),
                      end: Date(timeIntervalSince1970: start.rounded() + 30))
    }

    @Test func appendCreatesFileAndRoundTrips() async throws {
        let store = FocusLogStore(fileURL: url)
        let first = interval(start: 1_000)
        let second = interval(bundleID: "com.example.second", start: 2_000)
        try await store.append(first)
        try await store.append(second)

        #expect(try await store.readAll() == [first, second])
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 2)
        try? FileManager.default.removeItem(at: directory)
    }

    @Test func removeEntriesForOneApp() async throws {
        let store = FocusLogStore(fileURL: url)
        let keep = interval(bundleID: "com.keep", start: 1)
        try await store.append(keep)
        try await store.append(interval(bundleID: "com.Drop", start: 2))
        try await store.removeEntries(bundleID: "com.drop")
        #expect(try await store.readAll() == [keep])
        try? FileManager.default.removeItem(at: directory)
    }

    @Test func removeEntriesForOneWindow() async throws {
        let store = FocusLogStore(fileURL: url)
        let keep = interval(start: 1)
        let drop = interval(start: 2)
        try await store.append(keep)
        try await store.append(drop)
        try await store.append(FocusInterval(windowID: drop.windowID, bundleID: "com.example",
                                             start: Date(timeIntervalSince1970: 3), end: Date(timeIntervalSince1970: 40)))
        try await store.removeEntries(windowID: drop.windowID)
        #expect(try await store.readAll() == [keep])
        try? FileManager.default.removeItem(at: directory)
    }

    @Test func deleteAllRemovesFile() async throws {
        let store = FocusLogStore(fileURL: url)
        try await store.append(interval())
        try await store.deleteAll()
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try await store.readAll().isEmpty)
        try? FileManager.default.removeItem(at: directory)
    }

    @Test func skipsMalformedLines() async throws {
        let store = FocusLogStore(fileURL: url)
        let good = interval(start: 5)
        try await store.append(good)
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("not json\n".utf8))
        try handle.close()
        #expect(try await store.readAll() == [good])
        try? FileManager.default.removeItem(at: directory)
    }

    /// Only what the cards need: never a title, a file or a process ID.
    @Test func storesOnlyFocusTime() async throws {
        let store = FocusLogStore(fileURL: url)
        var period = interval(start: 1_000)
        period.pid = 42
        try await store.append(period)
        let line = try #require(try String(contentsOf: url, encoding: .utf8).split(separator: "\n").first)
        let fields = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
        #expect(Set(fields.keys) == ["windowID", "bundleID", "start", "end"])
        try? FileManager.default.removeItem(at: directory)
    }

    /// A log from an earlier version loses its titles, files, app names and process IDs, once.
    @MainActor
    @Test func oldLogsAreRewrittenOnce() async throws {
        let old = #"{"appName":"Notes","bundleID":"com.apple.Notes","document":"file:///Users/me/secret.txt","end":"2026-12-01T10:00:30Z","pid":42,"start":"2026-12-01T10:00:00Z","title":"Secret","windowID":"8D3C1F0E-6E4B-4C55-9E52-2C0F1C7A9B10"}"#
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data((old + "\n").utf8).write(to: url)
        let suite = "FocusLogStoreTests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }

        let history = FocusHistory(store: FocusLogStore(fileURL: url))
        await history.removeOldFields(defaults: defaults)
        let rewritten = try String(contentsOf: url, encoding: .utf8)
        #expect(rewritten.contains("com.apple.Notes"))
        for gone in ["Secret", "secret.txt", "appName", "title", "document", "pid"] { #expect(!rewritten.contains(gone)) }

        // Once: a later old-style line stays until retention or deletion removes it.
        try Data((old + "\n").utf8).write(to: url)
        await history.removeOldFields(defaults: defaults)
        #expect(try String(contentsOf: url, encoding: .utf8).contains("Secret"))
    }
}
