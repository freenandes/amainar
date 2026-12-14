import Foundation
import Testing
@testable import Amainar

struct FocusLogStoreTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "AmainarTests-\(UUID().uuidString)")
    var url: URL { directory.appending(path: "focus-log.jsonl") }

    func interval(bundleID: String = "com.example", title: String = "T", start: TimeInterval = 0) -> FocusInterval {
        FocusInterval(windowID: UUID(), bundleID: bundleID, appName: "Example", pid: 42, title: title,
                      document: "file:///tmp/a.txt", start: Date(timeIntervalSince1970: start.rounded()),
                      end: Date(timeIntervalSince1970: start.rounded() + 30))
    }

    @Test func appendCreatesFileAndRoundTrips() async throws {
        let store = FocusLogStore(fileURL: url)
        let first = interval(title: "First", start: 1_000)
        let second = interval(title: "Second \"quoted\"\nline", start: 2_000)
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
        try await store.append(FocusInterval(windowID: drop.windowID, bundleID: "com.example", appName: "Example", pid: 42,
                                             title: "Renamed", document: nil, start: Date(timeIntervalSince1970: 3),
                                             end: Date(timeIntervalSince1970: 40)))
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
}
