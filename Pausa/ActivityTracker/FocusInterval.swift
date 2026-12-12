import Foundation

/// One closed period of focus on a window. Written as one JSON line to the focus log.
struct FocusInterval: Codable, Equatable, Sendable {
    /// Stable for the window's lifetime while Pausa runs (survives title changes).
    var windowID: UUID
    var bundleID: String
    var appName: String
    var pid: Int32
    var title: String
    /// `kAXDocumentAttribute`, usually a file URL string.
    var document: String?
    var start: Date
    var end: Date

    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}
