import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A decoded image ready for display, plus the size of the original file in pixels
/// (already rotated by its EXIF orientation), which is what "100%" refers to.
struct LoadedImage: @unchecked Sendable {
    let image: CGImage
    let originalPixelSize: CGSize

    /// True when `image` has fewer pixels than the file, so zooming in needs a full decode.
    var isDownsampled: Bool { Double(max(image.width, image.height)) < max(originalPixelSize.width, originalPixelSize.height) - 1 }
}

enum ImageLoader {
    /// Decodes `url` at its full size (EXIF orientation applied), for viewing at 100% and above.
    /// For RAW files this is the embedded preview when it is (nearly) full size.
    static func loadFullResolution(url: URL) -> LoadedImage? {
        loadFitted(url: url, maxPixelSize: .max)
    }

    /// Decodes `url` so that its longer side is at most `maxPixelSize`, with EXIF
    /// orientation applied. Never upscales. Safe to call from any thread.
    static func loadFitted(url: URL, maxPixelSize: Int) -> LoadedImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions),
              CGImageSourceGetCount(source) > 0 else { return nil }

        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        var originalSize = orientedPixelSize(properties)
        let fullLongSide = Int(max(originalSize.width, originalSize.height))
        let target = fullLongSide > 0 ? min(maxPixelSize, fullLongSide) : maxPixelSize

        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        if target < .max { options[kCGImageSourceThumbnailMaxPixelSize] = target }

        var image: CGImage?
        let typeID = CGImageSourceGetType(source) as String?
        if let typeID, UTType(typeID)?.conforms(to: .rawImage) == true {
            // RAW files usually embed a large JPEG preview: much faster than developing the RAW.
            options[kCGImageSourceCreateThumbnailFromImageIfAbsent] = true
            if let preview = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
               Double(max(preview.width, preview.height)) >= Double(target) * 0.75 {
                image = preview
            }
            options[kCGImageSourceCreateThumbnailFromImageIfAbsent] = nil
        }
        if image == nil {
            // Ignore small embedded thumbnails (e.g. the 160 px one in most JPEGs).
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        guard let image else { return nil }

        if originalSize.width <= 0 || originalSize.height <= 0 {
            originalSize = CGSize(width: image.width, height: image.height)
        }
        return LoadedImage(image: image, originalPixelSize: originalSize)
    }

    /// Pixel size from image properties, swapped for EXIF orientations 5–8 (rotated 90°).
    static func orientedPixelSize(_ properties: [CFString: Any]) -> CGSize {
        let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
        let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        return (5...8).contains(orientation)
            ? CGSize(width: height, height: width)
            : CGSize(width: width, height: height)
    }
}
