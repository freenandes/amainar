import Foundation
import Observation

/// Says when there's a newer release, once the user turns it on. Amainar's only network access: once a day it
/// asks GitHub for the latest release, and the request says nothing about the user, their windows or this Mac.
@MainActor
@Observable
final class UpdateCheck {
    static let shared = UpdateCheck()

    private static let isOnKey = "checkForUpdates"
    private static let lastCheckKey = "lastUpdateCheck"
    private static let latestTagKey = "latestReleaseTag"

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let currentVersion: String
    @ObservationIgnored private let fetchLatestTag: () async throws -> String?

    var isOn: Bool {
        didSet {
            defaults.set(isOn, forKey: Self.isOnKey)
            Task { await checkIfDue() }
        }
    }

    /// Kept between launches: the next check may be hours away.
    private var latestTag: String?

    var newVersion: String? {
        isOn ? latestTag.flatMap { ReleaseVersion.newer(tag: $0, than: currentVersion) } : nil
    }

    init(
        defaults: UserDefaults = .standard,
        currentVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
        fetchLatestTag: @escaping () async throws -> String? = UpdateCheck.latestTagOnGitHub
    ) {
        self.defaults = defaults
        self.currentVersion = currentVersion
        self.fetchLatestTag = fetchLatestTag
        isOn = defaults.bool(forKey: Self.isOnKey)
        latestTag = defaults.string(forKey: Self.latestTagKey)
    }

    /// Looks every hour whether a check is due, so one missed while offline or asleep happens soon after.
    func start() {
        Task {
            while true {
                await checkIfDue()
                try? await Task.sleep(for: .seconds(60 * 60), tolerance: .seconds(5 * 60))
            }
        }
    }

    func checkIfDue(now: Date = .now) async {
        let lastCheck = defaults.object(forKey: Self.lastCheckKey) as? Date ?? .distantPast
        guard isOn, now.timeIntervalSince(lastCheck) >= 24 * 60 * 60 else { return }
        do {
            let tag = try await fetchLatestTag()
            // Any answer counts, even an error page: only being offline is worth asking again within the day.
            defaults.set(now, forKey: Self.lastCheckKey)
            if let tag {
                latestTag = tag
                defaults.set(tag, forKey: Self.latestTagKey)
            }
            Log.app.notice("checked for updates: \(self.newVersion == nil ? "none" : "new version", privacy: .public)")
        } catch {
            Log.app.notice("update check failed: \((error as NSError).code, privacy: .public)")
        }
    }

    private static func latestTagOnGitHub() async throws -> String? {
        struct Release: Decodable { let tagName: String }
        // No cookies and nothing on disk. By default the headers would tell the macOS version and the user's languages.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpAdditionalHeaders = ["User-Agent": "Amainar", "Accept-Language": "en"]
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (data, _) = try await session.data(from: URL(string: "https://api.github.com/repos/freenandes/amainar/releases/latest")!)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(Release.self, from: data).tagName
    }
}
