import Foundation

struct AvailableUpdate: Equatable, Sendable {
    struct Download: Equatable, Sendable {
        let url: URL
        let fileName: String
        let size: Int
        /// Lowercase hexadecimal.
        let sha256: String
    }

    let version: AppVersion
    /// The release notes, in Markdown.
    let notes: String
    let pageURL: URL
    /// nil when the release has no zip that can be verified: only the page can be offered.
    let download: Download?

    /// What changed, as plain text: the notes up to the rule that `make-release.sh` puts
    /// before requirements and checksum.
    var summary: String {
        let lines = notes.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        return lines.prefix { $0 != "---" }
            .map { $0.hasPrefix("- ") ? "• " + $0.dropFirst(2) : $0 }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum UpdateError: Error, Equatable {
    /// GitHub can't be reached.
    case network
    /// Too many requests from this address (GitHub allows 60 an hour).
    case rateLimited
    case invalidResponse
    /// The downloaded file isn't the published one.
    case corruptedDownload
    case cannotSave
    /// The running app has no version number (not started from ImagePir.app).
    case unknownCurrentVersion
}

/// Asks GitHub for the latest published release (drafts and prereleases are left out by the API).
struct UpdateChecker: Sendable {
    typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let repository = "dpirovano/ImagePir"
    static let releasesPage = URL(string: "https://github.com/\(repository)/releases/latest")!
    private let fetch: Fetch

    init(fetch: @escaping Fetch = Self.fetchFromNetwork) {
        self.fetch = fetch
    }

    /// The latest release if it is newer than `current`, otherwise nil. Throws `UpdateError`.
    func check(current: AppVersion) async throws -> AvailableUpdate? {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

        let data: Data, response: URLResponse
        do {
            (data, response) = try await fetch(request)
        } catch {
            throw UpdateError.network
        }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 403, 429: throw UpdateError.rateLimited
        default: throw UpdateError.invalidResponse
        }
        guard let release = try? JSONDecoder().decode(Release.self, from: data),
              let version = AppVersion(release.tag_name) else { throw UpdateError.invalidResponse }
        guard version > current else { return nil }

        // The tag is only digits, dots and "v" here (AppVersion accepted it).
        let base = "https://github.com/\(Self.repository)/releases"
        return AvailableUpdate(version: version,
                               notes: release.body ?? "",
                               pageURL: URL(string: "\(base)/tag/\(release.tag_name)")!,
                               download: Self.download(in: release, version: version, base: base))
    }

    private static func download(in release: Release, version: AppVersion, base: String) -> AvailableUpdate.Download? {
        let name = "ImagePir-\(version).zip"
        let address = "\(base)/download/\(release.tag_name)/\(name)"
        let prefix = "sha256:"
        guard let asset = release.assets.first(where: { $0.name == name }),
              asset.state == "uploaded", asset.browser_download_url == address, let url = URL(string: address),
              let digest = asset.digest?.lowercased(), digest.hasPrefix(prefix) else { return nil }
        let sha256 = String(digest.dropFirst(prefix.count))
        guard sha256.count == 64 else { return nil }
        return .init(url: url, fileName: name, size: asset.size, sha256: sha256)
    }

    private static func fetchFromNetwork(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        return try await session.data(for: request)
    }

    /// The fields used from GitHub's answer, with GitHub's names.
    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let state: String
            let size: Int
            let digest: String?
            let browser_download_url: String
        }
        let tag_name: String
        let body: String?
        let assets: [Asset]
    }
}
