import Foundation

/// Append-only JSON Lines log in `~/Library/Application Support/Amainar/focus-log.jsonl`.
/// One `FocusInterval` per line, so a focus switch never rewrites the whole file.
actor FocusLogStore {
    let fileURL: URL

    init(fileURL: URL = FocusLogStore.defaultURL) {
        self.fileURL = fileURL
    }

    static var defaultURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appending(path: "Amainar", directoryHint: .isDirectory).appending(path: "focus-log.jsonl")
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    func append(_ interval: FocusInterval) throws {
        var line = try Self.encoder.encode(interval)
        line.append(0x0A) // newline

        let fm = FileManager.default
        if !fm.fileExists(atPath: fileURL.path) {
            try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try line.write(to: fileURL, options: .atomic)
            return
        }
        let handle = try FileHandle(forWritingTo: fileURL)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }

    /// Reads every interval; malformed lines are skipped.
    func readAll() throws -> [FocusInterval] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return data.split(separator: 0x0A).compactMap { try? Self.decoder.decode(FocusInterval.self, from: Data($0)) }
    }

    /// Rewrites the log without the given app's entries (used when an app is excluded).
    func removeEntries(bundleID: String) throws {
        let id = bundleID.lowercased()
        try removeEntries { $0.bundleID.lowercased() == id }
    }

    /// Rewrites the log without the given window's entries (used when a window is hidden from its card).
    func removeEntries(windowID: UUID) throws {
        try removeEntries { $0.windowID == windowID }
    }

    /// Rewrites the log without the entries that ended before `date` (the history retention period).
    func removeEntries(endedBefore date: Date) throws {
        try removeEntries { $0.end < date }
    }

    /// Rewrites every entry as `FocusInterval` encodes it now, which drops fields older versions stored.
    func rewrite() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try write(readAll())
    }

    /// Whether the log has at least one entry.
    func hasEntries() throws -> Bool {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return false }
        return try !readAll().isEmpty
    }

    private func removeEntries(where shouldRemove: (FocusInterval) -> Bool) throws {
        let all = try readAll()
        let kept = all.filter { !shouldRemove($0) }
        guard kept.count != all.count else { return }
        try write(kept)
    }

    private func write(_ intervals: [FocusInterval]) throws {
        var data = Data()
        for interval in intervals {
            data.append(try Self.encoder.encode(interval))
            data.append(0x0A)
        }
        try data.write(to: fileURL, options: .atomic)
    }

    func deleteAll() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }
}
