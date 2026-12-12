import Foundation

/// Plain-language text shown on window cards. Pure, so it's unit-tested.
enum CardFormatting {
    /// "45 s", "12 min", "1 h 5 min", "2 h".
    static func focusDuration(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded(.down))
        if total < 60 { return "\(total) s" }
        let minutes = total / 60
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// "just now", "3 min ago", "2 h ago", "1 d ago".
    static func relativeTime(since date: Date, now: Date) -> String {
        let seconds = Int(max(0, now.timeIntervalSince(date)))
        if seconds < 60 { return "just now" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) min ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours) h ago" }
        return "\(hours / 24) d ago"
    }

    /// Footer line: "12 min of focus · 3 min ago".
    static func focusSummary(_ focus: WindowFocus?, now: Date) -> String {
        guard let focus else { return "Not focused since Pausa started" }
        return "\(focusDuration(focus.total)) of focus · \(relativeTime(since: focus.lastFocus, now: now))"
    }

    static func title(_ title: String, appName: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled \(appName) window" : trimmed
    }

    /// File name from `kAXDocumentAttribute`, or nil when it adds nothing to the title.
    static func documentName(_ document: String?, title: String) -> String? {
        guard let document, !document.isEmpty else { return nil }
        let name: String
        if let url = URL(string: document), url.isFileURL || url.scheme != nil {
            name = url.lastPathComponent
        } else {
            name = (document as NSString).lastPathComponent
        }
        guard !name.isEmpty, name != "/" else { return nil }
        let stem = (name as NSString).deletingPathExtension
        if title.localizedCaseInsensitiveContains(name) || (!stem.isEmpty && title.localizedCaseInsensitiveContains(stem)) {
            return nil
        }
        return name
    }
}
