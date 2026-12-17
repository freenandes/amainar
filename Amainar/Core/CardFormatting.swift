import Foundation

/// What window cards show: plain-language text, and the thumbnail's proportions. Pure, so it's unit-tested.
enum CardFormatting {
    /// "45 s", "12 min", "1 h 5 min", "2 h".
    static func focusDuration(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded(.down))
        if total < 60 { return Copy.Card.seconds(total) }
        let minutes = total / 60
        if minutes < 60 { return Copy.Card.minutes(minutes) }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? Copy.Card.hours(hours) : Copy.Card.hoursAndMinutes(hours, rest)
    }

    /// Footer line: "12 min of focus".
    static func focusSummary(_ focus: WindowFocus?) -> String {
        guard let focus else { return Copy.Card.notFocused }
        return Copy.Card.focus(focusDuration(focus.total))
    }

    /// The window's title, or "Untitled window" (the card names the app right above it).
    static func title(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Copy.Card.untitled : trimmed
    }

    /// Where the window is, next to the app's name: "Minimized", or "On this desktop" for windows you can see
    /// without switching desktops. Windows on other desktops have none.
    static func place(isMinimized: Bool, isOnOtherDesktop: Bool) -> String? {
        if isMinimized { return Copy.Card.minimized }
        return isOnOtherDesktop ? nil : Copy.Card.onThisDesktop
    }

    /// A window as a menu item, like its card: "Google Chrome — Inbox", on one line, long titles ending in "…".
    /// Just "Claude" when the title is only the app's name, rather than saying it twice.
    /// The thumbnail's proportions, from the window's size, so its card is laid out before the picture arrives:
    /// no taller than square, and 16:10 for a window with no size.
    static func thumbnailAspectRatio(_ size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 16 / 10 }
        return max(size.width / size.height, 1)
    }

    static func menuTitle(_ cardTitle: String, appName: String, maxLength: Int = 60) -> String {
        let oneLine = cardTitle.split(whereSeparator: \.isNewline).joined(separator: " ")
        if oneLine.caseInsensitiveCompare(appName) == .orderedSame { return appName }
        let short = oneLine.count > maxLength ? String(oneLine.prefix(maxLength - 1)) + "…" : oneLine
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
