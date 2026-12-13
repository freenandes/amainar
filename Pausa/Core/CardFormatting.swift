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

    /// Footer line: "12 min of focus". How recent it was shows in the order of the cards.
    static func focusSummary(_ focus: WindowFocus?) -> String {
        guard let focus else { return "Not focused since Pausa started" }
        return "\(focusDuration(focus.total)) of focus"
    }

    /// The window's title, or "Untitled window" (the card names the app right above it).
    static func title(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled window" : trimmed
    }

    /// A window named in a list of several apps' windows: "Google Chrome — Inbox", shortened to one line.
    static func listName(_ title: String, appName: String, maxTitleLength: Int = 60) -> String {
        let trimmed = self.title(title)
        let short = trimmed.count > maxTitleLength ? String(trimmed.prefix(maxTitleLength - 1)) + "…" : trimmed
        return "\(appName) — \(short)"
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
