import Foundation

/// Where Settings › About's links go. They open in the browser: Amainar itself never connects.
enum AboutLinks {
    static let repository = URL(string: "https://github.com/freenandes/amainar")!
    /// The releases page, until there are release notes of their own.
    static let releaseNotes = repository.appending(path: "releases")

    /// A new issue on the bug report form (`.github/ISSUE_TEMPLATE/bug_report.yml`), the versions filled in.
    static func bugReport(appVersion: String, macOS: OperatingSystemVersion) -> URL {
        repository.appending(path: "issues/new").appending(queryItems: [
            URLQueryItem(name: "template", value: "bug_report.yml"),
            URLQueryItem(name: "amainar-version", value: appVersion),
            URLQueryItem(name: "macos-version", value: "\(macOS.majorVersion).\(macOS.minorVersion).\(macOS.patchVersion)"),
        ])
    }
}
