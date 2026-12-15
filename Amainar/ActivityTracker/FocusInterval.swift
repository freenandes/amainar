import AppKit

/// One closed period of focus on a window. Written as one JSON line to the focus log, with only what adding up
/// focus time and forgetting an app or a window need: never the window's title, file or process.
struct FocusInterval: Codable, Equatable, Sendable {
    /// Stable for the window's lifetime while Amainar runs (survives title changes); a new one at each launch.
    var windowID: UUID
    var bundleID: String
    /// Only while Amainar runs: not written to the log.
    var pid: Int32 = 0
    var start: Date
    var end: Date

    private enum CodingKeys: String, CodingKey {
        case windowID, bundleID, start, end
    }

    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

extension FocusInterval {
    /// A period on a window of `app` that starts, and so far ends, at `start`.
    init(windowID: UUID, app: NSRunningApplication, start: Date) {
        self.init(windowID: windowID, bundleID: app.bundleIdentifier ?? "", pid: app.processIdentifier, start: start, end: start)
    }
}
