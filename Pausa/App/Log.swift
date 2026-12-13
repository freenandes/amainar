import os

/// Diagnostics in the unified log (`log show --predicate 'subsystem == "dev.pausa.Pausa"'`).
/// Never logs keystrokes, window titles or anything a user typed or viewed.
enum Log {
    static let hotkey = Logger(subsystem: "dev.pausa.Pausa", category: "hotkey")
    static let overlay = Logger(subsystem: "dev.pausa.Pausa", category: "overlay")
    static let app = Logger(subsystem: "dev.pausa.Pausa", category: "app")
    static let tracker = Logger(subsystem: "dev.pausa.Pausa", category: "tracker")
}
