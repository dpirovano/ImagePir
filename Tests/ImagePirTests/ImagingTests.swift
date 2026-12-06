import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ImagePir

@Suite struct CanvasGeometryTests {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

    @Test func largeLandscapeFitsWidth() {
        let rect = CanvasGeometry.fitRect(
            imagePixelSize: CGSize(width: 6000, height: 4000), in: screen, backingScale: 2)
        #expect(rect.width == 1473)
        #expect(rect.height == 982)
        #expect(abs(rect.midX - screen.midX) <= 0.5)
    }

    @Test func largePortraitFitsHeight() {
        let rect = CanvasGeometry.fitRect(
            imagePixelSize: CGSize(width: 4000, height: 6000), in: screen, backingScale: 2)
        #expect(rect.height == 982)
        #expect(abs(rect.width - 654.5) <= 0.5)
    }

    @Test func smallImageIsNotEnlarged() {
        // 800×600 px on a Retina screen is 400×300 pt at 100%.
        let rect = CanvasGeometry.fitRect(
            imagePixelSize: CGSize(width: 800, height: 600), in: screen, backingScale: 2)
        #expect(rect.size == CGSize(width: 400, height: 300))
        #expect(rect.origin == CGPoint(x: 556, y: 341))
    }

    @Test func degenerateInputs() {
        #expect(CanvasGeometry.fitRect(imagePixelSize: .zero, in: screen, backingScale: 2) == .zero)
        #expect(CanvasGeometry.fitRect(imagePixelSize: CGSize(width: 10, height: 10), in: .zero, backingScale: 2) == .zero)
    }
}

@Suite struct ImageLoaderTests {
    @Test func orientationSwapsSize() {
        let props: [CFString: Any] = [
            kCGImagePropertyPixelWidth: 6000, kCGImagePropertyPixelHeight: 4000, kCGImagePropertyOrientation: 6,
        ]
        #expect(ImageLoader.orientedPixelSize(props) == CGSize(width: 4000, height: 6000))
    }

    @Test func decodesAndDownsamplesAPNG() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePir-\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: url) }
        try writePNG(width: 3000, height: 1000, to: url)

        let loaded = try #require(ImageLoader.loadFitted(url: url, maxPixelSize: 600))
        #expect(loaded.originalPixelSize == CGSize(width: 3000, height: 1000))
        #expect(loaded.image.width == 600)
        #expect(loaded.image.height == 200)

        let notUpscaled = try #require(ImageLoader.loadFitted(url: url, maxPixelSize: 10_000))
        #expect(notUpscaled.image.width == 3000)
    }

    @Test func unreadableFileReturnsNil() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePir-\(UUID()).jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not an image".utf8).write(to: url)
        #expect(ImageLoader.loadFitted(url: url, maxPixelSize: 600) == nil)
    }

    @Test func commonFormatsAreSupported() {
        for type in [UTType.jpeg, .png, .heic, .tiff, .gif, .bmp, .webP] {
            #expect(SupportedTypes.isSupported(type), "\(type.identifier)")
        }
        #expect(SupportedTypes.isSupported(UTType.plainText) == false)
    }

    private func writePNG(width: Int, height: Int, to url: URL) throws {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }
}
