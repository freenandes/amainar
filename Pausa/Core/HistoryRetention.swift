import Foundation

/// How long focus history is kept. Older entries are removed as soon as the period is shortened, and from then on.
enum HistoryRetention: String, CaseIterable, Sendable {
    case oneDay
    case oneWeek
    case oneMonth
    case forever

    static let `default` = HistoryRetention.oneWeek

    /// Entries that ended before this date go; nil keeps everything.
    func cutoff(now: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .oneDay: calendar.date(byAdding: .day, value: -1, to: now)
        case .oneWeek: calendar.date(byAdding: .day, value: -7, to: now)
        case .oneMonth: calendar.date(byAdding: .month, value: -1, to: now)
        case .forever: nil
        }
    }
}
