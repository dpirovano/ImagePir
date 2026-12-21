import AppKit
import Observation

/// What the menu talks to: looks for updates, on request or once a day, and downloads them.
/// It shows nothing by itself except the downloaded zip in the Finder.
@MainActor @Observable
final class UpdateController {
    enum State: Equatable {
        case idle, checking, upToDate
        case available(AvailableUpdate)
        case downloading(AvailableUpdate)
        case downloaded(URL)
        case failed(UpdateError)
    }

    private(set) var state = State.idle
    /// An automatic check found a version to propose. Not called for `checkNow()`,
    /// whose outcome is always in `state`.
    @ObservationIgnored var onUpdateFound: ((AvailableUpdate) -> Void)?

    var checksAutomatically: Bool {
        didSet { defaults.set(checksAutomatically, forKey: Key.automatic) }
    }

    /// The work in progress, for the tests to wait on.
    @ObservationIgnored private(set) var task: Task<Void, Never>?

    private enum Key {
        static let automatic = "ChecksForUpdatesAutomatically"
        static let lastCheck = "LastUpdateCheck"
        static let skipped = "SkippedUpdateVersion"
    }
    private static let interval: TimeInterval = 24 * 60 * 60

    private let current: AppVersion?
    private let checker: UpdateChecker
    private let downloader: UpdateDownloader
    private let defaults: UserDefaults
    private let now: () -> Date
    private let reveal: (URL) -> Void
    private let openPage: (URL) -> Void

    @ObservationIgnored private var isChecking = false
    /// The check in progress was asked for by the user, so every outcome is reported.
    @ObservationIgnored private var isManual = false

    init(current: AppVersion? = .current,
         checker: UpdateChecker = UpdateChecker(),
         downloader: UpdateDownloader = UpdateDownloader(),
         defaults: UserDefaults = .standard,
         now: @escaping () -> Date = Date.init,
         reveal: @escaping (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) },
         openPage: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }) {
        self.current = current
        self.checker = checker
        self.downloader = downloader
        self.defaults = defaults
        checksAutomatically = defaults.object(forKey: Key.automatic) as? Bool ?? true
        self.now = now
        self.reveal = reveal
        self.openPage = openPage
    }

    // MARK: Checking

    /// Checks right away, whatever the last check or the skipped version, and reports any outcome.
    func checkNow() {
        guard !isDownloading else { return }
        guard let current else { state = .failed(.unknownCurrentVersion); return }
        isManual = true
        state = .checking
        if isChecking { return } // an automatic check is already asking: its answer is reported
        task?.cancel() // an automatic check still waiting to start
        isChecking = true
        task = Task { await check(current: current) }
    }

    /// To call at launch: checks in silence, at most once a day, after the first photo had time to load.
    func checkAutomaticallyIfDue(after delay: Duration = .seconds(5)) {
        guard let current, task == nil, isDue else { return }
        task = Task(priority: .utility) {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            guard isDue else { task = nil; return }
            isChecking = true
            await check(current: current)
        }
    }

    /// Automatic checks no longer propose this version.
    func skip(_ update: AvailableUpdate) {
        defaults.set(update.version.description, forKey: Key.skipped)
        if state == .available(update) { state = .idle }
    }

    private var isDownloading: Bool {
        if case .downloading = state { true } else { false }
    }

    private var isDue: Bool {
        guard checksAutomatically else { return false }
        guard let last = defaults.object(forKey: Key.lastCheck) as? Date else { return true }
        return abs(now().timeIntervalSince(last)) >= Self.interval // abs: the clock may have been moved back
    }

    private func check(current: AppVersion) async {
        let result: Result<AvailableUpdate?, UpdateError>
        do {
            result = .success(try await checker.check(current: current))
        } catch {
            result = .failure(error as? UpdateError ?? .invalidResponse)
        }
        let manual = isManual
        isChecking = false
        isManual = false
        task = nil

        switch result {
        case .success(let update?):
            // A release just published may still be missing its zip: ask again at the next launch.
            if update.download != nil { recordCheck() }
            if manual {
                state = .available(update)
            } else if update.download != nil, checksAutomatically, !isSkipped(update) {
                state = .available(update)
                onUpdateFound?(update)
            }
        case .success(nil):
            recordCheck()
            if manual { state = .upToDate }
        case .failure(let error):
            if error != .network { recordCheck() } // GitHub did answer
            if manual { state = .failed(error) }
        }
    }

    private func recordCheck() {
        defaults.set(now(), forKey: Key.lastCheck)
    }

    private func isSkipped(_ update: AvailableUpdate) -> Bool {
        defaults.string(forKey: Key.skipped).flatMap(AppVersion.init) == update.version
    }

    // MARK: Downloading

    /// Downloads the zip and shows it in the Finder; without a zip, opens the release page.
    func download(_ update: AvailableUpdate) {
        guard !isChecking, !isDownloading else { return }
        guard let download = update.download else { openPage(update.pageURL); return }
        task?.cancel()
        state = .downloading(update)
        task = Task {
            do {
                let file = try await downloader.download(download)
                state = .downloaded(file)
                reveal(file)
            } catch {
                state = .failed(error as? UpdateError ?? .cannotSave)
            }
            task = nil
        }
    }
}
