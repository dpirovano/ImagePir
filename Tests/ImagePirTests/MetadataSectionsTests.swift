import Foundation
import ImageIO
import Testing
@testable import ImagePir

@Suite struct MetadataSectionsTests {
    let italian = Locale(identifier: "it_IT")
    let rome = TimeZone(identifier: "Europe/Rome")!

    private var properties: [CFString: Any] {
        [
            kCGImagePropertyPixelWidth: 6048, kCGImagePropertyPixelHeight: 4024,
            kCGImagePropertyDepth: 8, kCGImagePropertyColorModel: "RGB",
            kCGImagePropertyProfileName: "Adobe RGB (1998)", kCGImagePropertyOrientation: 1,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "NIKON CORPORATION", kCGImagePropertyTIFFModel: "NIKON Z 6_2",
                kCGImagePropertyTIFFSoftware: "Ver.01.60",
            ] as [CFString: Any],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:10:12 14:32:05",
                kCGImagePropertyExifLensModel: "NIKKOR Z 24-70mm f/4 S",
                kCGImagePropertyExifFNumber: 5.6, kCGImagePropertyExifExposureTime: 0.004,
                kCGImagePropertyExifISOSpeedRatings: [200], kCGImagePropertyExifFocalLength: 35.0,
                kCGImagePropertyExifExposureBiasValue: -0.6666667, kCGImagePropertyExifExposureProgram: 3,
                kCGImagePropertyExifMeteringMode: 5, kCGImagePropertyExifFlash: 16,
            ] as [CFString: Any],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 45.4642, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 9.19, kCGImagePropertyGPSLongitudeRef: "E",
                kCGImagePropertyGPSAltitude: 122.4,
            ] as [CFString: Any],
        ]
    }

    private func sections() -> [MetadataSection] {
        let file = FileInfo(size: 24_300_000, created: nil, modified: nil, typeDescription: "immagine NEF")
        return MetadataSections.build(url: URL(fileURLWithPath: "/Foto/2026/DSC_1234.NEF"), properties: properties,
                                      file: file, locale: italian, timeZone: rome)
    }

    private func value(_ section: String, _ label: String) -> String? {
        sections().first { $0.title == section && !$0.isRaw }?.rows.first { $0.label == label }?.value
    }

    @Test func readableSectionsComeFirstInOrder() {
        let titles = sections().filter { !$0.isRaw }.map(\.title)
        #expect(titles == ["File", "Image", "Capture", "Location"]) // no IPTC data: section left out
    }

    @Test func fileAndImageRows() {
        #expect(value("File", "Folder") == "/Foto/2026")
        #expect(value("File", "Size") == "24,3 MB (24.300.000 byte)")
        #expect(value("File", "Created") == nil)
        #expect(value("Image", "Pixels") == "6048 × 4024 (24,3 MP)")
        #expect(value("Image", "Color profile") == "Adobe RGB (1998)")
        #expect(value("Image", "Orientation") == "Normal")
    }

    @Test func shootingRows() {
        #expect(value("Capture", "Exposure compensation") == "−0,7 EV")
        #expect(value("Capture", "Exposure program") == "Aperture priority")
        #expect(value("Capture", "Metering") == "Matrix")
        #expect(value("Capture", "Flash") == "Did not fire")
        #expect(value("Capture", "Shutter speed") == "1/250 s")
    }

    @Test func positionRows() {
        #expect(value("Location", "Latitude") == "45,46420° N")
        #expect(value("Location", "Altitude") == "122 m")
    }

    @Test func rawSectionsListEveryDictionary() {
        let raw = sections().filter(\.isRaw)
        #expect(raw.map(\.title) == ["General", "Exif", "GPS", "TIFF"])
        let exif = raw.first { $0.title == "Exif" }
        #expect(exif?.rows.first { $0.label == "ISOSpeedRatings" }?.value == "200")
    }

    @Test func describeValues() {
        #expect(MetadataSections.describe(Data(count: 12)) == "<12 byte>")
        #expect(MetadataSections.describe([1, 2, 3]) == "1, 2, 3")
        #expect(MetadataSections.describe(String(repeating: "a", count: 400)).count == 301)
    }

    @Test func exposureBiasFormatting() {
        #expect(MetadataSections.exposureBias(0, locale: italian) == "0 EV")
        #expect(MetadataSections.exposureBias(1, locale: italian) == "+1 EV")
        #expect(MetadataSections.exposureBias(0.3333, locale: italian) == "+0,3 EV")
    }
}
