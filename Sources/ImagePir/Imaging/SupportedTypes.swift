import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The image types this Mac's ImageIO can decode (JPEG, PNG, HEIC, TIFF, GIF, BMP,
/// WebP, AVIF, JPEG XL, PSD, camera RAW formats…).
enum SupportedTypes {
    static let all: [UTType] = {
        let ids = CGImageSourceCopyTypeIdentifiers() as? [String] ?? []
        return ids.compactMap(UTType.init)
    }()

    nonisolated(unsafe) private static var cache: [String: Bool] = [:]
    private static let lock = NSLock()

    static func isSupported(_ type: UTType) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let known = cache[type.identifier] { return known }
        let result = all.contains { type.conforms(to: $0) }
        cache[type.identifier] = result
        return result
    }

    static func isSupported(_ url: URL) -> Bool {
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
            ?? UTType(filenameExtension: url.pathExtension)
        guard let type else { return false }
        return isSupported(type)
    }
}
