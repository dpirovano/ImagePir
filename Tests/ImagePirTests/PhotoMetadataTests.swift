import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ImagePir

@Suite struct PhotoMetadataTests {
    let italian = Locale(identifier: "it_IT")
    let rome = TimeZone(identifier: "Europe/Rome")!

    @Test func aperture() {
        let cases: [(Double, String)] = [
            (8.0, "f/8"), (5.6, "f/5.6"), (1.4, "f/1.4"), (2.0, "f/2"), (7.1, "f/7.1"), (2.8000001, "f/2.8"),
        ]
        for (value, expected) in cases {
            let formatted = PhotoMetadata.formatAperture(value)
            #expect(formatted == expected)
        }
    }

    @Test func exposure() {
        let cases: [(Double, String)] = [
            (1.0 / 250, "1/250 s"), (1.0 / 8000, "1/8000 s"), (1.0 / 3, "1/3 s"), (0.4, "0,4 s"),
            (1.0, "1 s"), (2.5, "2,5 s"), (30.0, "30 s"), (0.5, "1/2 s"), (1.0 / 60.000001, "1/60 s"),
        ]
        for (value, expected) in cases {
            let formatted = PhotoMetadata.formatExposure(value, locale: italian)
            #expect(formatted == expected)
        }
    }

    @Test func focalLengthAndSize() {
        #expect(PhotoMetadata.formatFocalLength(50, locale: italian) == "50 mm")
        #expect(PhotoMetadata.formatFocalLength(5.7, locale: italian) == "5,7 mm")
        #expect(PhotoMetadata.formatFileSize(24_300_000, locale: italian) == "24,3 MB")
    }

    @Test func camera() {
        let cases: [(String, String, String)] = [
            ("NIKON CORPORATION", "NIKON Z 6_2", "NIKON Z 6_2"),
            ("Canon", "Canon EOS R5", "Canon EOS R5"),
            ("SONY", "ILCE-7M4", "SONY ILCE-7M4"),
            ("FUJIFILM", "X-T5", "FUJIFILM X-T5"),
            ("Apple", "iPhone 15 Pro", "Apple iPhone 15 Pro"),
            ("OLYMPUS IMAGING CORP.  ", "E-M1MarkII", "OLYMPUS E-M1MarkII"),
        ]
        for (make, model, expected) in cases {
            let name = PhotoMetadata.cameraName(make: make, model: model)
            #expect(name == expected)
        }
    }

    @Test func cameraWithMissingParts() {
        #expect(PhotoMetadata.cameraName(make: nil, model: "X100V") == "X100V")
        #expect(PhotoMetadata.cameraName(make: "Leica", model: " ") == "Leica")
        #expect(PhotoMetadata.cameraName(make: nil, model: nil) == nil)
    }

    @Test func exifDates() {
        let expected = DateComponents(year: 2026, month: 10, day: 12, hour: 14, minute: 32, second: 5)
        #expect(PhotoMetadata.parseExifDate("2026:10:12 14:32:05") == expected)
        #expect(PhotoMetadata.parseExifDate("0000:00:00 00:00:00") == nil)
        #expect(PhotoMetadata.parseExifDate("garbage") == nil)
        #expect(PhotoMetadata.parseExifDate(nil) == nil)
    }

    @Test func formatNames() {
        #expect(PhotoMetadata.formatName(forExtension: "jpg") == "JPEG")
        #expect(PhotoMetadata.formatName(forExtension: "NEF") == "NEF")
        #expect(PhotoMetadata.formatName(forExtension: "heic") == "HEIC")
    }

    private var sampleProperties: [CFString: Any] {
        [
            kCGImagePropertyPixelWidth: 6048, kCGImagePropertyPixelHeight: 4024,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "NIKON CORPORATION", kCGImagePropertyTIFFModel: "NIKON Z 6_2",
            ] as [CFString: Any],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:10:12 14:32:05",
                kCGImagePropertyExifLensModel: "NIKKOR Z 24-70mm f/4 S",
                kCGImagePropertyExifFNumber: 5.6, kCGImagePropertyExifExposureTime: 0.004,
                kCGImagePropertyExifISOSpeedRatings: [200], kCGImagePropertyExifFocalLength: 35.0,
            ] as [CFString: Any],
        ]
    }

    @Test func overlayLinesForAFullyTaggedPhoto() {
        let metadata = PhotoMetadata(url: URL(fileURLWithPath: "/tmp/DSC_1234.NEF"),
                                     properties: sampleProperties, fileSize: 24_300_000)
        #expect(metadata.overlayLines(locale: italian, timeZone: rome) == [
            "DSC_1234.NEF",
            "24,3 MB · NEF · 6048 × 4024",
            "12/10/2026, 14:32:05",
            "NIKON Z 6_2 · NIKKOR Z 24-70mm f/4 S",
            "f/5.6 · 1/250 s · ISO 200 · 35 mm",
        ])
    }

    @Test func overlayLinesWithoutExif() {
        let metadata = PhotoMetadata(url: URL(fileURLWithPath: "/tmp/screenshot.png"),
                                     properties: [kCGImagePropertyPixelWidth: 800, kCGImagePropertyPixelHeight: 600],
                                     fileSize: 93_242)
        #expect(metadata.overlayLines(locale: italian, timeZone: rome) == ["screenshot.png", "93 kB · PNG · 800 × 600"])
    }

    @Test func readsMetadataFromARealFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePir-\(UUID()).jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let context = try #require(CGContext(
            data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        var properties = sampleProperties
        properties[kCGImagePropertyPixelWidth] = nil
        properties[kCGImagePropertyPixelHeight] = nil
        properties[kCGImagePropertyOrientation] = 6
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))

        let metadata = PhotoMetadata.read(url: url)
        #expect(metadata.pixelSize == CGSize(width: 200, height: 300)) // rotated by orientation 6
        #expect(metadata.camera == "NIKON Z 6_2")
        #expect(metadata.lens == "NIKKOR Z 24-70mm f/4 S")
        #expect(metadata.aperture == 5.6)
        #expect(metadata.exposureTime == 0.004)
        #expect(metadata.iso == 200)
        #expect(metadata.dateTaken?.hour == 14)
        #expect((metadata.fileSize ?? 0) > 0)
        #expect(metadata.format == "JPEG")
    }

    @Test func unreadableFileStillHasNameAndSize() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePir-\(UUID()).jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("garbage".utf8).write(to: url)
        let metadata = PhotoMetadata.read(url: url)
        #expect(metadata.fileSize == 7)
        #expect(metadata.pixelSize == nil)
        #expect(metadata.overlayLines(locale: italian).count == 2)
    }
}
