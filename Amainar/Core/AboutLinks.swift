import Foundation

/// The web pages Amainar links to. They open in the browser: Amainar itself doesn't connect to them.
enum AboutLinks {
    static let repository = URL(string: "https://github.com/freenandes/amainar")!
    static let sponsor = URL(string: "https://github.com/sponsors/freenandes")!
    /// The releases page, until there are release notes of their own.
    static let releaseNotes = repository.appending(path: "releases")

    /// Always the newest one. Fixed here, never taken from what `UpdateCheck` receives.
    static let latestRelease = releaseNotes.appending(path: "latest")

    /// A new issue on the bug report form (`.github/ISSUE_TEMPLATE/bug_report.yml`), the versions filled in.
    static func bugReport(appVersion: String, macOS: OperatingSystemVersion) -> URL {
        repository.appending(path: "issues/new").appending(queryItems: [
            URLQueryItem(name: "template", value: "bug_report.yml"),
            URLQueryItem(name: "amainar-version", value: appVersion),
            URLQueryItem(name: "macos-version", value: "\(macOS.majorVersion).\(macOS.minorVersion).\(macOS.patchVersion)"),
        ])
    }
}
