import AppKit
import ApplicationServices

/// One closed period of focus on a window. Written as one JSON line to the focus log.
struct FocusInterval: Codable, Equatable, Sendable {
    /// Stable for the window's lifetime while Amainar runs (survives title changes).
    var windowID: UUID
    var bundleID: String
    // Only written: to the focus log, by the synthesized Codable conformance, which the analyzer can't see.
    // swiftlint:disable:next unused_declaration
    var appName: String
    var pid: Int32
    var title: String
    /// `kAXDocumentAttribute`, usually a file URL string.
    var document: String?
    var start: Date
    var end: Date

    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

extension FocusInterval {
    /// A period on `window` of `app` that starts, and so far ends, at `start`. Reads the window's title and document.
    init(windowID: UUID, window: AXUIElement, app: NSRunningApplication, start: Date) {
        self.init(
            windowID: windowID,
            bundleID: app.bundleIdentifier ?? "",
            appName: app.localizedName ?? app.bundleIdentifier ?? "Unknown",
            pid: app.processIdentifier,
            title: AX.string(window, kAXTitleAttribute) ?? "",
            document: AX.string(window, kAXDocumentAttribute),
            start: start,
            end: start
        )
    }
}
