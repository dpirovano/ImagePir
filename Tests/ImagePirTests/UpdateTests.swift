import CryptoKit
import Foundation
import Testing
@testable import ImagePir

@Suite @MainActor struct UpdateTests {
    // MARK: Fake GitHub

    nonisolated static let zip = Data("the new version".utf8)
    nonisolated static let zipHash = SHA256.hash(data: zip).map { String(format: "%02x", $0) }.joined()

    nonisolated static func json(tag: String = "v1.2.0", asset: String = "ImagePir-1.2.0.zip", state: String = "uploaded",
                                 url: String = "https://github.com/dpirovano/ImagePir/releases/download/v1.2.0/ImagePir-1.2.0.zip",
                                 digest: String? = "sha256:\(zipHash)") -> String {
        let digest = digest.map { "\"\($0)\"" } ?? "null"
        return """
        {"tag_name": "\(tag)", "body": "- News", "assets": [
          {"name": "\(asset).sha256", "state": "uploaded", "size": 85, "digest": null, "browser_download_url": "https://github.com/x"},
          {"name": "\(asset)", "state": "\(state)", "size": \(zip.count), "digest": \(digest), "browser_download_url": "\(url)"}]}
        """
    }

    nonisolated static func response(_ url: URL, _ status: Int) -> URLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    private func checker(_ json: String = json(), status: Int = 200) -> UpdateChecker {
        UpdateChecker { (Data(json.utf8), Self.response($0.url!, status)) }
    }

    private let offline = UpdateChecker { _ in throw URLError(.notConnectedToInternet) }

    private func downloader(to folder: URL, content: Data = zip, status: Int = 200) -> UpdateDownloader {
        UpdateDownloader(folder: folder) { url in
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try content.write(to: file)
            return (file, Self.response(url, status))
        }
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePirUpdate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func contents(_ folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    private let old = AppVersion("1.0.3")!

    // MARK: Versions

    @Test func versionsCompareByNumber() throws {
        func v(_ text: String) throws -> AppVersion { try #require(AppVersion(text)) }
        #expect(try v("1.0.10") > v("1.0.9"))
        #expect(try v("v2.0") > v("1.9.9"))
        #expect(try v("1.1") == v("v1.1.0"))
        #expect(try v("1.0.1") > v("1"))
        #expect(try !(v("1.0.3") < v("1.0.3")))
        for text in ["", "v", "1..2", "1.0-beta", "1.+2", "-1", "1.0/..", "99999999999999999999"] {
            #expect(AppVersion(text) == nil, "\(text)")
        }
    }

    // MARK: Checker

    @Test func newerReleaseIsFound() async throws {
        let update = try #require(try await checker().check(current: old))
        #expect(update.version.description == "1.2.0")
        #expect(update.notes == "- News")
        #expect(update.pageURL.absoluteString == "https://github.com/dpirovano/ImagePir/releases/tag/v1.2.0")
        #expect(update.download?.fileName == "ImagePir-1.2.0.zip")
        #expect(update.download?.sha256 == Self.zipHash)
    }

    @Test func summaryLeavesOutTheTechnicalPart() {
        let update = AvailableUpdate(version: old, notes: "- One\r\n  more\r\n- Two\r\n\r\n---\r\n\r\nSHA-256",
                                     pageURL: UpdateChecker.releasesPage, download: nil)
        #expect(update.summary == "• One\n  more\n• Two")
    }

    @Test func sameOrOlderReleaseIsNotAnUpdate() async throws {
        for text in ["1.2.0", "1.2", "1.3.0"] {
            #expect(try await checker().check(current: AppVersion(text)!) == nil, "\(text)")
        }
    }

    @Test func unverifiableZipIsNotOffered() async throws {
        let answers = [
            Self.json(asset: "Other.zip"),
            Self.json(state: "starter"),
            Self.json(digest: nil),
            Self.json(digest: "sha256:abc"),
            Self.json(url: "https://example.com/ImagePir-1.2.0.zip"),
            Self.json(url: "http://github.com/dpirovano/ImagePir/releases/download/v1.2.0/ImagePir-1.2.0.zip"),
        ]
        for answer in answers {
            let update = try #require(try await checker(answer).check(current: old))
            #expect(update.download == nil, "\(answer)")
        }
    }

    @Test func failuresAreTold() async {
        await #expect(throws: UpdateError.network) { try await offline.check(current: old) }
        await #expect(throws: UpdateError.rateLimited) { try await checker(status: 403).check(current: old) }
        await #expect(throws: UpdateError.rateLimited) { try await checker(status: 429).check(current: old) }
        await #expect(throws: UpdateError.invalidResponse) { try await checker(status: 404).check(current: old) }
        await #expect(throws: UpdateError.invalidResponse) { try await checker("<html>").check(current: old) }
        await #expect(throws: UpdateError.invalidResponse) { try await checker(Self.json(tag: "nightly")).check(current: old) }
    }

    // MARK: Downloader

    @Test func verifiedZipIsSavedWithoutOverwriting() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("mine".utf8).write(to: folder.appendingPathComponent("ImagePir-1.2.0.zip"))
        let download = try #require(try await checker().check(current: old)?.download)

        let file = try await downloader(to: folder).download(download)
        #expect(file.lastPathComponent == "ImagePir-1.2.0 2.zip")
        #expect(try Data(contentsOf: file) == Self.zip)
        #expect(try Data(contentsOf: folder.appendingPathComponent("ImagePir-1.2.0.zip")) == Data("mine".utf8))
        #expect(try file.resourceValues(forKeys: [.quarantinePropertiesKey]).quarantineProperties != nil)
    }

    @Test func wrongFileIsDiscarded() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let download = try #require(try await checker().check(current: old)?.download)
        let sameSize = Data("THE NEW VERSION".utf8)
        for content in [sameSize, Data()] {
            await #expect(throws: UpdateError.corruptedDownload) {
                try await downloader(to: folder, content: content).download(download)
            }
        }
        await #expect(throws: UpdateError.invalidResponse) {
            try await downloader(to: folder, status: 404).download(download)
        }
        #expect(try contents(folder).isEmpty)
        await #expect(throws: UpdateError.cannotSave) {
            try await downloader(to: folder.appendingPathComponent("missing")).download(download)
        }
    }

    // MARK: Controller

    /// A controller with its own preferences, a movable clock and a record of what it told.
    @MainActor private final class Bench {
        let suite = "ImagePirUpdate-\(UUID().uuidString)"
        let defaults: UserDefaults
        var date = Date(timeIntervalSince1970: 1_800_000_000)
        var proposed: [AvailableUpdate] = []
        var revealed: [URL] = []
        var pages: [URL] = []

        init() { defaults = UserDefaults(suiteName: suite)! }
        func close() { defaults.removePersistentDomain(forName: suite) }

        func controller(_ checker: UpdateChecker, downloader: UpdateDownloader = UpdateDownloader(),
                        current: AppVersion? = AppVersion("1.0.3")) -> UpdateController {
            let controller = UpdateController(current: current, checker: checker, downloader: downloader, defaults: defaults,
                                              now: { self.date }, reveal: { self.revealed.append($0) },
                                              openPage: { self.pages.append($0) })
            controller.onUpdateFound = { self.proposed.append($0) }
            return controller
        }

        /// One launch of the app.
        func launch(_ checker: UpdateChecker) async -> UpdateController {
            let controller = controller(checker)
            controller.checkAutomaticallyIfDue(after: .zero)
            await controller.task?.value
            return controller
        }
    }

    @Test func automaticCheckRunsOnceADay() async {
        let bench = Bench()
        defer { bench.close() }
        _ = await bench.launch(checker())
        #expect(bench.proposed.count == 1)
        bench.date += 23 * 3600
        _ = await bench.launch(checker())
        #expect(bench.proposed.count == 1)
        bench.date += 3600
        let controller = await bench.launch(checker())
        #expect(bench.proposed.count == 2)

        controller.checksAutomatically = false
        bench.date += 48 * 3600
        _ = await bench.launch(checker())
        #expect(bench.proposed.count == 2)
    }

    @Test func automaticCheckIsSilentAndRetriesWhenItLearnedNothing() async {
        let bench = Bench()
        defer { bench.close() }
        // Neither being offline nor a release still without its zip counts as the check of the day.
        for checker in [offline, checker(Self.json(asset: "Other.zip"))] {
            let controller = await bench.launch(checker)
            #expect(controller.state == .idle)
        }
        #expect(bench.proposed.isEmpty)
        _ = await bench.launch(checker())
        #expect(bench.proposed.count == 1)
    }

    @Test func skippedVersionIsProposedOnlyOnRequest() async throws {
        let bench = Bench()
        defer { bench.close() }
        let first = await bench.launch(checker())
        first.skip(try #require(bench.proposed.first))
        #expect(first.state == .idle)

        bench.date += 25 * 3600
        let second = await bench.launch(checker())
        #expect(bench.proposed.count == 1)
        second.checkNow()
        await second.task?.value
        #expect(second.state == .available(bench.proposed[0]))
    }

    @Test func manualCheckReportsEveryOutcome() async {
        let bench = Bench()
        defer { bench.close() }
        func state(_ checker: UpdateChecker, current: AppVersion?) async -> UpdateController.State {
            let controller = bench.controller(checker, current: current)
            controller.checkNow()
            await controller.task?.value
            return controller.state
        }
        #expect(await state(checker(), current: AppVersion("1.2.0")) == .upToDate)
        #expect(await state(offline, current: old) == .failed(.network))
        #expect(await state(checker(status: 403), current: old) == .failed(.rateLimited))
        #expect(await state(checker(), current: nil) == .failed(.unknownCurrentVersion))
        #expect(bench.proposed.isEmpty)
    }

    @Test func manualCheckReplacesAWaitingAutomaticOne() async {
        let bench = Bench()
        defer { bench.close() }
        let controller = bench.controller(checker())
        controller.checkAutomaticallyIfDue(after: .seconds(60))
        controller.checkNow()
        #expect(controller.state == .checking)
        await controller.task?.value
        #expect(controller.state != .checking)
        #expect(bench.proposed.isEmpty)
    }

    @Test func manualCheckTakesOverARunningAutomaticOne() async {
        let bench = Bench()
        defer { bench.close() }
        let (started, signal) = AsyncStream<Void>.makeStream()
        let (gate, opener) = AsyncStream<Void>.makeStream()
        let controller = bench.controller(UpdateChecker { request in
            signal.yield()
            for await _ in gate { break }
            return (Data(Self.json().utf8), Self.response(request.url!, 200))
        })
        controller.checkAutomaticallyIfDue(after: .zero)
        for await _ in started { break }
        #expect(controller.state == .idle)
        controller.checkNow()
        #expect(controller.state == .checking)
        let task = controller.task
        opener.yield()
        await task?.value
        guard case .available = controller.state else { Issue.record("\(controller.state)"); return }
        #expect(bench.proposed.isEmpty)
    }

    @Test func downloadEndsInTheFinderOrOnThePage() async throws {
        let bench = Bench()
        defer { bench.close() }
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let controller = bench.controller(checker(), downloader: downloader(to: folder))
        let update = try #require(try await checker().check(current: old))
        controller.download(update)
        #expect(controller.state == .downloading(update))
        controller.checkNow() // ignored meanwhile
        await controller.task?.value
        #expect(bench.revealed.map(\.lastPathComponent) == ["ImagePir-1.2.0.zip"])
        #expect(controller.state == .downloaded(try #require(bench.revealed.first)))

        let pageOnly = try #require(try await checker(Self.json(digest: nil)).check(current: old))
        controller.download(pageOnly)
        #expect(bench.pages == [pageOnly.pageURL])
    }

    // MARK: Real GitHub

    @Test(.enabled(if: ProcessInfo.processInfo.environment["IMAGEPIR_TEST_NETWORK"] != nil))
    func realReleaseIsFoundAndVerified() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let update = try #require(try await UpdateChecker().check(current: AppVersion("1.0.2")!))
        #expect(try await UpdateChecker().check(current: update.version) == nil)
        let file = try await UpdateDownloader(folder: folder).download(try #require(update.download))
        #expect(try contents(folder) == [file.lastPathComponent])
        #expect(file.lastPathComponent == "ImagePir-\(update.version).zip")
    }
}
