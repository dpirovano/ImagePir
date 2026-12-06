import Foundation
import os

/// Everything shown for one photo: the screen-sized image (nil if unreadable) and its metadata.
struct PhotoEntry: @unchecked Sendable {
    let image: LoadedImage?
    let overlay: PhotoMetadata
    let sections: [MetadataSection]
    /// The file's modification date when it was read, to notice when it changes.
    var modified: Date?
}

/// Decodes photos off the main thread, shares work already under way, keeps the photos
/// around the current one in memory and decodes the next ones ahead of time.
@MainActor
final class ImagePipeline {
    nonisolated static let signposter = OSSignposter(subsystem: "io.github.dpirovano.ImagePir", category: "Loading")

    /// Longest side, in pixels, of screen-sized decodes. Changing it empties the cache.
    var maxPixelSize: Int {
        didSet { if maxPixelSize != oldValue { removeAll() } }
    }
    let capacity: Int

    private var cache: [URL: PhotoEntry] = [:]
    private var recency: [URL] = [] // least recently used first
    private var inFlight: [URL: (id: UUID, task: Task<PhotoEntry?, Never>)] = [:]

    init(maxPixelSize: Int, capacity: Int = 7) {
        self.maxPixelSize = maxPixelSize
        self.capacity = capacity
    }

    func cached(_ url: URL) -> PhotoEntry? {
        guard let entry = cache[url] else { return nil }
        touch(url)
        return entry
    }

    var cachedURLs: Set<URL> { Set(cache.keys) }
    var inFlightURLs: Set<URL> { Set(inFlight.keys) }

    /// The photo at `url`, from the cache, from a decode already under way, or decoded now.
    /// `allowPreview` lets a RAW come back as its quick embedded preview (see `refine`).
    /// Returns nil only if the work was cancelled.
    func load(_ url: URL, allowPreview: Bool = true) async -> PhotoEntry? {
        if let entry = cached(url) { return entry }
        let task = inFlight[url]?.task ?? start(url, allowPreview: allowPreview, priority: .userInitiated)
        return await task.value
    }

    /// Replaces a preview entry with a proper decode.
    func refine(_ url: URL) async -> PhotoEntry? {
        if let entry = cache[url], entry.image?.isPreview != true { return entry }
        if let task = inFlight[url]?.task { _ = await task.value }
        if let entry = cache[url], entry.image?.isPreview != true { return entry }
        return await start(url, allowPreview: false, priority: .userInitiated, replacing: true).value
    }

    /// Decodes these photos in the background, in order, unless cached or under way.
    func prefetch(_ urls: [URL]) {
        for url in urls where cache[url] == nil && inFlight[url] == nil {
            start(url, allowPreview: false, priority: .utility)
        }
    }

    /// Cancels work and forgets photos outside `urls` (the current one and its neighbours),
    /// keeping at most `capacity` photos.
    func keep(_ urls: Set<URL>) {
        for (url, work) in inFlight where !urls.contains(url) {
            work.task.cancel()
            inFlight[url] = nil
        }
        while cache.count > capacity, let oldest = recency.first(where: { !urls.contains($0) }) {
            evict(oldest)
        }
    }

    /// Forgets cached photos that are no longer in `files` or whose file changed since it
    /// was read, and returns them.
    @discardableResult
    func forgetStale(keeping files: Set<URL>) -> Set<URL> {
        var stale: Set<URL> = []
        for (url, entry) in cache {
            // FileManager rather than URL resource values, which are cached.
            let modified = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
            if !files.contains(url) || modified != entry.modified { stale.insert(url) }
        }
        for url in stale { evict(url) }
        for (url, work) in inFlight where !files.contains(url) {
            work.task.cancel()
            inFlight[url] = nil
        }
        return stale
    }

    func removeAll() {
        inFlight.values.forEach { $0.task.cancel() }
        inFlight.removeAll()
        cache.removeAll()
        recency.removeAll()
    }

    /// Waits for the decodes under way (for tests).
    func waitForAll() async {
        while let work = inFlight.values.first {
            _ = await work.task.value
        }
    }

    // MARK: Private

    @discardableResult
    private func start(_ url: URL, allowPreview: Bool, priority: TaskPriority,
                       replacing: Bool = false) -> Task<PhotoEntry?, Never> {
        let maxPixelSize = self.maxPixelSize
        let id = UUID()
        let task = Task(priority: priority) { [weak self] () -> PhotoEntry? in
            let entry = await Self.decode(url, maxPixelSize: maxPixelSize, allowPreview: allowPreview)
            guard let self else { return entry }
            if self.inFlight[url]?.id == id { self.inFlight[url] = nil }
            guard let entry, !Task.isCancelled, self.maxPixelSize == maxPixelSize else { return entry }
            if replacing || self.cache[url] == nil || self.cache[url]?.image?.isPreview == true {
                self.store(entry, for: url)
            }
            return entry
        }
        inFlight[url] = (id, task)
        return task
    }

    @concurrent
    private static func decode(_ url: URL, maxPixelSize: Int, allowPreview: Bool) async -> PhotoEntry? {
        guard !Task.isCancelled else { return nil }
        let state = signposter.beginInterval("decode", id: signposter.makeSignpostID(),
                                             "\(url.lastPathComponent, privacy: .public)")
        defer { signposter.endInterval("decode", state) }
        let image = ImageLoader.loadFitted(url: url, maxPixelSize: maxPixelSize, allowPreview: allowPreview)
        guard !Task.isCancelled else { return nil }
        let metadata = MetadataReader.read(url: url)
        return PhotoEntry(image: image, overlay: metadata.overlay, sections: metadata.sections,
                          modified: metadata.file.modified)
    }

    private func store(_ entry: PhotoEntry, for url: URL) {
        cache[url] = entry
        touch(url)
        while cache.count > capacity, let oldest = recency.first, oldest != url {
            evict(oldest)
        }
    }

    private func touch(_ url: URL) {
        recency.removeAll { $0 == url }
        recency.append(url)
    }

    private func evict(_ url: URL) {
        cache[url] = nil
        recency.removeAll { $0 == url }
    }
}
