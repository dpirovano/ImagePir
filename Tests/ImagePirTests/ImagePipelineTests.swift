import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ImagePir

@MainActor @Suite struct ImagePipelineTests {
    let dir: URL
    let files: [URL]

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePirPipeline-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var urls: [URL] = []
        for index in 0..<5 {
            let url = dir.appendingPathComponent("IMG_\(index).png")
            try Self.writePNG(width: 1200, height: 800, to: url)
            urls.append(url)
        }
        let broken = dir.appendingPathComponent("broken.jpg")
        try Data("nope".utf8).write(to: broken)
        files = urls + [broken]
    }

    static func writePNG(width: Int, height: Int, to url: URL) throws {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    @Test func loadDecodesAndCaches() async throws {
        let pipeline = ImagePipeline(maxPixelSize: 600)
        let entry = try #require(await pipeline.load(files[0]))
        #expect(entry.image?.image.width == 600)
        #expect(entry.overlay.fileName == "IMG_0.png")
        #expect(pipeline.cached(files[0]) != nil)
    }

    @Test func concurrentLoadsShareOneDecode() async throws {
        let pipeline = ImagePipeline(maxPixelSize: 600)
        async let first = pipeline.load(files[1])
        async let second = pipeline.load(files[1])
        let (a, b) = await (first, second)
        let imageA = try #require(a?.image?.image)
        let imageB = try #require(b?.image?.image)
        #expect(imageA === imageB)
    }

    @Test func prefetchFillsTheCache() async {
        let pipeline = ImagePipeline(maxPixelSize: 600)
        pipeline.prefetch([files[2], files[3]])
        #expect(pipeline.inFlightURLs == [files[2], files[3]])
        await pipeline.waitForAll()
        #expect(pipeline.cachedURLs == [files[2], files[3]])
    }

    @Test func keepEvictsOldPhotosAndCancelsFarWork() async {
        let pipeline = ImagePipeline(maxPixelSize: 600, capacity: 2)
        for url in files.prefix(3) { _ = await pipeline.load(url) }
        #expect(pipeline.cachedURLs.count == 2)
        pipeline.prefetch([files[3]])
        pipeline.keep([files[2]])
        #expect(pipeline.inFlightURLs.isEmpty)
        #expect(pipeline.cachedURLs.contains(files[2]))
    }

    @Test func screenSizeChangeEmptiesTheCache() async {
        let pipeline = ImagePipeline(maxPixelSize: 600)
        _ = await pipeline.load(files[0])
        pipeline.maxPixelSize = 900
        #expect(pipeline.cachedURLs.isEmpty)
        let entry = await pipeline.load(files[0])
        #expect(entry?.image?.image.width == 900)
    }

    @Test func unreadableFileStillHasMetadata() async throws {
        let pipeline = ImagePipeline(maxPixelSize: 600)
        let entry = try #require(await pipeline.load(files[5]))
        #expect(entry.image == nil)
        #expect(entry.overlay.fileName == "broken.jpg")
    }

    @Test func prefetchOrderFollowsTheDirection() {
        #expect(ViewerWindowController.prefetchOrder(around: 5, count: 10, direction: 1) == [6, 7, 4])
        #expect(ViewerWindowController.prefetchOrder(around: 5, count: 10, direction: -1) == [4, 3, 6])
        #expect(ViewerWindowController.prefetchOrder(around: 9, count: 10, direction: 1) == [8])
        #expect(ViewerWindowController.prefetchOrder(around: 0, count: 1, direction: 1).isEmpty)
    }
}

/// Folder of real camera files named by IMAGEPIR_TEST_IMAGES (RAW files are too large,
/// and too personal, to keep in the repository).
private let rawSampleFolder = ProcessInfo.processInfo.environment["IMAGEPIR_TEST_IMAGES"].map { URL(fileURLWithPath: $0) }

@Suite(.enabled(if: rawSampleFolder != nil, "set IMAGEPIR_TEST_IMAGES to a folder of RAW files"))
struct RawSampleTests {
    static var folder: URL? { rawSampleFolder }

    static var rawFiles: [URL] {
        guard let folder else { return [] }
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls.map { $0.resolvingSymlinksInPath() }.filter {
            UTType(filenameExtension: $0.pathExtension)?.conforms(to: .rawImage) == true
        }
    }

    @Test func fittedAndFullDecodesHaveTheRightSize() throws {
        let files = Self.rawFiles
        #expect(!files.isEmpty)
        for url in files {
            let fitted = try #require(ImageLoader.loadFitted(url: url, maxPixelSize: 3024), "\(url.lastPathComponent)")
            let original = fitted.originalPixelSize
            let longSide = Int(max(original.width, original.height))
            #expect(max(fitted.image.width, fitted.image.height) == min(3024, longSide), "\(url.lastPathComponent)")
            #expect((fitted.image.width > fitted.image.height) == (original.width > original.height), "\(url.lastPathComponent)")
            #expect(!fitted.isPreview)

            let full = try #require(ImageLoader.loadFullResolution(url: url))
            #expect(abs(Double(full.image.width) - original.width) <= 2, "\(url.lastPathComponent)")
            #expect(abs(Double(full.image.height) - original.height) <= 2, "\(url.lastPathComponent)")
        }
    }

    /// Core Image's development must look like ImageIO's (same orientation, not upside down).
    @Test func coreImageDevelopmentMatchesImageIO() throws {
        for url in Self.rawFiles {
            let developed = try #require(RawDeveloper.develop(url: url, maxPixelSize: 512))
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let reference = try #require(CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 512,
            ] as CFDictionary))
            let same = try difference(developed, reference, flipped: false)
            let upsideDown = try difference(developed, reference, flipped: true)
            #expect(same < upsideDown, "\(url.lastPathComponent): \(same) vs \(upsideDown)")
        }
    }

    /// Mean brightness difference of two images reduced to 16×16 grey.
    private func difference(_ a: CGImage, _ b: CGImage, flipped: Bool) throws -> Double {
        func pixels(_ image: CGImage, flip: Bool) throws -> [UInt8] {
            let context = try #require(CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 16,
                                                 space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
            if flip { context.translateBy(x: 0, y: 16); context.scaleBy(x: 1, y: -1) }
            context.draw(image, in: CGRect(x: 0, y: 0, width: 16, height: 16))
            return Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: 256))
        }
        let pa = try pixels(a, flip: flipped), pb = try pixels(b, flip: false)
        return zip(pa, pb).map { abs(Double($0) - Double($1)) }.reduce(0, +) / 256
    }
}
