import CoreServices
import CryptoKit
import Foundation

/// Downloads the zip of a release, verifies it and only then puts it in the Downloads folder.
struct UpdateDownloader: Sendable {
    /// Downloads to a temporary file that the caller must move or delete.
    typealias Fetch = @Sendable (URL) async throws -> (URL, URLResponse)

    private let folder: URL
    private let fetch: Fetch

    init(folder: URL = .downloadsDirectory, fetch: @escaping Fetch = Self.fetchFromNetwork) {
        self.folder = folder
        self.fetch = fetch
    }

    /// Returns the saved file. Throws `UpdateError`.
    func download(_ download: AvailableUpdate.Download) async throws -> URL {
        let temporary: URL, response: URLResponse
        do {
            (temporary, response) = try await fetch(download.url)
        } catch {
            throw UpdateError.network
        }
        defer { try? FileManager.default.removeItem(at: temporary) } // no-op once moved

        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.invalidResponse }
        guard let actual = try? Self.sizeAndHash(of: temporary),
              actual.size == download.size, actual.sha256 == download.sha256 else { throw UpdateError.corruptedDownload }
        do {
            try Self.quarantine(temporary, from: download.url)
            return try move(temporary, named: download.fileName)
        } catch {
            throw UpdateError.cannotSave
        }
    }

    private static func sizeAndHash(of file: URL) throws -> (size: Int, sha256: String) {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        var size = 0
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
            size += chunk.count
        }
        return (size, hasher.finalize().map { String(format: "%02x", $0) }.joined())
    }

    /// URLSession doesn't mark its files as downloaded: without this, Gatekeeper would skip
    /// the check it makes on the same zip downloaded with a browser.
    private static func quarantine(_ file: URL, from source: URL) throws {
        var values = URLResourceValues()
        values.quarantineProperties = [
            kLSQuarantineAgentNameKey as String: "ImagePir",
            kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String,
            kLSQuarantineDataURLKey as String: source,
        ]
        var file = file
        try file.setResourceValues(values)
    }

    /// Never overwrites: "name.zip", then "name 2.zip", "name 3.zip"…
    private func move(_ file: URL, named name: String) throws -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var number = 1
        while true {
            let target = folder.appendingPathComponent(number == 1 ? name : "\(base) \(number).\(ext)")
            do {
                try FileManager.default.moveItem(at: file, to: target)
                return target
            } catch CocoaError.fileWriteFileExists where number < 1000 {
                number += 1
            }
        }
    }

    private static func fetchFromNetwork(_ url: URL) async throws -> (URL, URLResponse) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30 // without receiving data, not in total
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        return try await session.download(from: url)
    }
}
