import ServiceManagement

/// "Open at login" via macOS's standard login items (System Settings › General › Login Items, or
/// Login Items & Extensions from macOS 15).
@MainActor
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
