import CoreGraphics
import Foundation
import ImageIO

/// Decodes small previews for the thumbnail strip in the background, a few at a time,
/// and keeps recent ones in memory.
final class ThumbnailProvider: @unchecked Sendable {
    static let shared = ThumbnailProvider()

    /// Longest side of a thumbnail in pixels (2× the strip's cell size, for Retina).
    static let pixelSize = 256

    private let cache = NSCache<NSURL, CGImage>() // thread-safe
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "ImagePir.thumbnails"
        queue.maxConcurrentOperationCount = 4
        queue.qualityOfService = .userInitiated
        return queue
    }()

    init() {
        cache.totalCostLimit = 200 * 1024 * 1024 // bytes of decoded thumbnails
    }

    func forget(_ url: URL) {
        cache.removeObject(forKey: url as NSURL)
    }

    func cached(_ url: URL) -> CGImage? {
        cache.object(forKey: url as NSURL)
    }

    /// Decodes the thumbnail for `url`; `completion` runs on the main thread,
    /// and not at all if the request is cancelled first.
    @discardableResult
    func request(_ url: URL, completion: @escaping @MainActor (CGImage?) -> Void) -> ThumbnailRequest {
        let request = ThumbnailRequest()
        queue.addOperation {
            guard !request.isCancelled else { return }
            let image = ImageLoader.loadThumbnail(url: url, maxPixelSize: Self.pixelSize)
            if let image { self.cache.setObject(image, forKey: url as NSURL, cost: image.bytesPerRow * image.height) }
            let box = ImageBox(image: image)
            DispatchQueue.main.async {
                guard !request.isCancelled else { return }
                MainActor.assumeIsolated { completion(box.image) }
            }
        }
        return request
    }
}

/// Handle to cancel a pending thumbnail (e.g. when its cell scrolls away).
final class ThumbnailRequest: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock(); cancelled = true; lock.unlock()
    }
}

private struct ImageBox: @unchecked Sendable {
    let image: CGImage?
}

extension ImageLoader {
    /// A small preview, preferring the thumbnail embedded in the file when it is big enough.
    static func loadThumbnail(url: URL, maxPixelSize: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0 else { return nil }
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
        ]
        if let embedded = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
           Double(max(embedded.width, embedded.height)) >= Double(maxPixelSize) * 0.6 {
            return embedded
        }
        options[kCGImageSourceCreateThumbnailFromImageIfAbsent] = nil
        options[kCGImageSourceCreateThumbnailFromImageAlways] = true
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
