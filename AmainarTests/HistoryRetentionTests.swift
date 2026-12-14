import Foundation
import Testing
@testable import Amainar

struct HistoryRetentionTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    @Test func cutoffs() {
        #expect(HistoryRetention.oneDay.cutoff(now: now, calendar: calendar) == now.addingTimeInterval(-86_400))
        #expect(HistoryRetention.oneWeek.cutoff(now: now, calendar: calendar) == now.addingTimeInterval(-7 * 86_400))
        #expect(HistoryRetention.oneMonth.cutoff(now: now, calendar: calendar)! < now.addingTimeInterval(-27 * 86_400))
        #expect(HistoryRetention.forever.cutoff(now: now, calendar: calendar) == nil)
        #expect(HistoryRetention.default == .oneWeek)
    }

    @Test func storeRemovesEntriesThatEndedBeforeTheCutoff() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "AmainarTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FocusLogStore(fileURL: directory.appending(path: "focus-log.jsonl"))
        #expect(try await !store.hasEntries())

        func interval(endingAt end: TimeInterval) -> FocusInterval {
            FocusInterval(windowID: UUID(), bundleID: "com.example", appName: "Example", pid: 1, title: "T",
                          document: nil, start: Date(timeIntervalSince1970: end - 10), end: Date(timeIntervalSince1970: end))
        }
        let old = interval(endingAt: 1_000)
        let recent = interval(endingAt: 5_000)
        try await store.append(old)
        try await store.append(recent)
        #expect(try await store.hasEntries())

        try await store.removeEntries(endedBefore: Date(timeIntervalSince1970: 2_000))
        #expect(try await store.readAll() == [recent])

        try await store.removeEntries(endedBefore: Date(timeIntervalSince1970: 9_000))
        #expect(try await !store.hasEntries())
    }
}
