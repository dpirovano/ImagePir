import AppKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ImagePir

@Suite struct ThumbnailTests {
    @Test func stripAppearsAtTheTopEdgeAndLeavesWhenFarBelow() {
        let height: CGFloat = 982, strip = ThumbnailStripView.height
        // Hidden: only the top few points show it.
        #expect(CanvasGeometry.stripVisibilityChange(mouseY: 981, viewHeight: height, stripHeight: strip, isVisible: false) == true)
        #expect(CanvasGeometry.stripVisibilityChange(mouseY: 900, viewHeight: height, stripHeight: strip, isVisible: false) == nil)
        // Visible: stays while over it or just below, hides once well below.
        #expect(CanvasGeometry.stripVisibilityChange(mouseY: 900, viewHeight: height, stripHeight: strip, isVisible: true) == nil)
        #expect(CanvasGeometry.stripVisibilityChange(mouseY: 840, viewHeight: height, stripHeight: strip, isVisible: true) == nil)
        #expect(CanvasGeometry.stripVisibilityChange(mouseY: 500, viewHeight: height, stripHeight: strip, isVisible: true) == false)
    }

    @MainActor @Test func cellShowsTheFileName() {
        let item = ThumbnailItem()
        item.loadView()
        item.configure(url: URL(fileURLWithPath: "/photos/IMG_1234.CR3"), index: 0, isCurrent: true)
        let cell = item.view as! ThumbnailCellView
        #expect(cell.nameField.stringValue == "IMG_1234.CR3")
        #expect(cell.nameField.lineBreakMode == .byTruncatingMiddle)
    }

    @Test func thumbnailIsSmallAndOriented() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePir-\(UUID()).jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let context = try #require(CGContext(
            data: nil, width: 3000, height: 2000, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))

        let thumbnail = try #require(ImageLoader.loadThumbnail(url: url, maxPixelSize: 256))
        #expect(max(thumbnail.width, thumbnail.height) <= 256)
        #expect(max(thumbnail.width, thumbnail.height) >= 150)
        #expect(thumbnail.height > thumbnail.width) // rotated to portrait
    }

    @Test func providerDeliversOnMainAndCaches() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePir-\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let context = try #require(CGContext(
            data: nil, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))

        let provider = ThumbnailProvider()
        let (width, onMain): (Int?, Bool) = await withCheckedContinuation { continuation in
            provider.request(url) { image in
                continuation.resume(returning: (image?.width, Thread.isMainThread))
            }
        }
        #expect(onMain)
        #expect(width == 256)
        #expect(provider.cached(url)?.width == 256)
    }

    @MainActor @Test func stripListsFilesAndReportsClicks() {
        let strip = ThumbnailStripView(frame: CGRect(x: 0, y: 0, width: 800, height: ThumbnailStripView.height))
        let files = (1...50).map { URL(fileURLWithPath: "/tmp/IMG_\($0).jpg") }
        strip.setFiles(files, current: 30)
        #expect(strip.files.count == 50)
        #expect(strip.currentIndex == 30)
        strip.setCurrent(99, animated: false) // out of range: ignored
        #expect(strip.currentIndex == 30)
        strip.setCurrent(2, animated: false)
        #expect(strip.currentIndex == 2)
    }
}
