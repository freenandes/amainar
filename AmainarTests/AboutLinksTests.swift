import Foundation
import Testing
@testable import Amainar

struct AboutLinksTests {
    @Test func latestReleaseOpensTheNewestOne() {
        #expect(AboutLinks.latestRelease.absoluteString == "https://github.com/freenandes/amainar/releases/latest")
    }

    /// Opens the bug report form with both versions filled in, by the form's field IDs.
    @Test func bugReportFillsInTheVersions() {
        let url = AboutLinks.bugReport(appVersion: "0.1.0 (1)", macOS: OperatingSystemVersion(majorVersion: 15, minorVersion: 2, patchVersion: 0))
        #expect(url.absoluteString == "https://github.com/freenandes/amainar/issues/new?template=bug_report.yml&amainar-version=0.1.0%20(1)&macos-version=15.2.0")
    }
}
