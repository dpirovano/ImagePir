import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A decoded image ready for display, plus the size of the original file in pixels
/// (already rotated by its EXIF orientation), which is what "100%" refers to.
struct LoadedImage: @unchecked Sendable {
    let image: CGImage
    let originalPixelSize: CGSize
    /// A quick, lower-quality stand-in (a RAW's small embedded preview) to be replaced
    /// by a proper decode.
    var isPreview = false

    /// True when `image` has fewer pixels than the file, so zooming in needs a full decode.
    var isDownsampled: Bool { Double(max(image.width, image.height)) < max(originalPixelSize.width, originalPixelSize.height) - 1 }
}

enum ImageLoader {
    /// Decodes `url` at its full size (EXIF orientation applied), for viewing at 100% and above.
    /// For RAW files this is the embedded preview when it is (nearly) full size, otherwise
    /// the RAW developed by Core Image.
    static func loadFullResolution(url: URL) -> LoadedImage? {
        loadFitted(url: url, maxPixelSize: .max)
    }

    /// Decodes `url` so that its longer side is at most `maxPixelSize`, with EXIF
    /// orientation applied. Never upscales. Safe to call from any thread.
    ///
    /// With `allowPreview`, a RAW whose embedded preview is too small for the screen
    /// returns that preview at once (marked `isPreview`) instead of developing the RAW.
    static func loadFitted(url: URL, maxPixelSize: Int, allowPreview: Bool = false) -> LoadedImage? {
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
        var isPreview = false
        let typeID = CGImageSourceGetType(source) as String?
        if let typeID, UTType(typeID)?.conforms(to: .rawImage) == true {
            // Embedded preview only (no flags = never develop the RAW here).
            let preview = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            let previewSide = preview.map { Double(max($0.width, $0.height)) } ?? 0
            if previewSide >= Double(target) * 0.75 {
                image = preview // Nikon, Canon…: a full-size JPEG is embedded, much faster than developing
            } else if allowPreview, previewSide >= 640 {
                image = preview
                isPreview = true
            } else {
                image = RawDeveloper.develop(url: url, maxPixelSize: target < .max ? target : nil)
            }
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
        return LoadedImage(image: image, originalPixelSize: originalSize, isPreview: isPreview)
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

/// Develops camera RAW files with Core Image (about 30% faster than ImageIO's own RAW path
/// on 60 MP Sony files). Output is oriented and in Display P3.
enum RawDeveloper {
    private static let context = CIContext(options: [.cacheIntermediates: false, .name: "ImagePir.raw"])
    private static let colorSpace = CGColorSpace(name: CGColorSpace.displayP3)!

    /// Develops `url`, scaled so its longer side is at most `maxPixelSize` (nil = full size).
    static func develop(url: URL, maxPixelSize: Int?) -> CGImage? {
        guard let filter = CIRAWFilter(imageURL: url) else { return nil }
        let native = filter.nativeSize
        let longSide = max(native.width, native.height)
        if let maxPixelSize, longSide > 0, CGFloat(maxPixelSize) < longSide {
            filter.scaleFactor = Float(CGFloat(maxPixelSize) / longSide)
        }
        guard let output = filter.outputImage else { return nil }
        let extent = output.extent.integral
        guard extent.width > 0, extent.height > 0,
              let bitmap = CGContext(data: nil, width: Int(extent.width), height: Int(extent.height),
                                     bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = bitmap.data
        else { return nil }
        // Render now, in the background, rather than lazily when the image is first drawn.
        context.render(output, toBitmap: data, rowBytes: bitmap.bytesPerRow, bounds: extent,
                       format: .RGBA8, colorSpace: colorSpace)
        return bitmap.makeImage()
    }
}
