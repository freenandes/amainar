import os

/// Diagnostics in the unified log (`log show --predicate 'subsystem == "dev.amainar.Amainar"'`).
/// Never logs keystrokes, window titles or anything a user typed or viewed.
enum Log {
    static let hotkey = Logger(subsystem: "dev.amainar.Amainar", category: "hotkey")
    static let overlay = Logger(subsystem: "dev.amainar.Amainar", category: "overlay")
    static let app = Logger(subsystem: "dev.amainar.Amainar", category: "app")
    static let tracker = Logger(subsystem: "dev.amainar.Amainar", category: "tracker")
}
