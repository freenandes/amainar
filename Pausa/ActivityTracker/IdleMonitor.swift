import CoreGraphics
import Foundation

enum IdleMonitor {
    /// Seconds since the last keyboard, mouse or trackpad event in this login session.
    static func secondsSinceLastInput() -> TimeInterval {
        // kCGAnyInputEventType == ~0
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
}
