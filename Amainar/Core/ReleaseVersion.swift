import Foundation

enum ReleaseVersion {
    /// The version a release is tagged with, "v0.2.0", if it's newer than `current`. The tag comes from the
    /// internet and ends up in the menu, so anything shaped differently counts as no new version.
    static func newer(tag: String, than current: String) -> String? {
        guard tag.wholeMatch(of: /v[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}/) != nil else { return nil }
        let version = String(tag.dropFirst())
        return current.compare(version, options: .numeric) == .orderedAscending ? version : nil
    }
}
