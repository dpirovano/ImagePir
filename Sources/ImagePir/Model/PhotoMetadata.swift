import CoreGraphics
import Foundation
import ImageIO

/// The facts about a photo shown in the overlay, read from the file and its EXIF/TIFF data.
struct PhotoMetadata: Equatable, Sendable {
    var fileName: String
    var fileSize: Int64?
    var format: String
    var pixelSize: CGSize?
    /// Shooting time as recorded by the camera ("wall clock" time, no time zone applied).
    var dateTaken: DateComponents?
    var camera: String?
    var lens: String?
    var aperture: Double?
    var exposureTime: Double?
    var iso: Int?
    var focalLength: Double?

    init(url: URL, properties: [CFString: Any], fileSize: Int64? = nil) {
        fileName = url.lastPathComponent
        self.fileSize = fileSize
        format = Self.formatName(forExtension: url.pathExtension)

        let size = ImageLoader.orientedPixelSize(properties)
        pixelSize = size.width > 0 && size.height > 0 ? size : nil

        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let aux = properties[kCGImagePropertyExifAuxDictionary] as? [CFString: Any] ?? [:]

        dateTaken = Self.parseExifDate(exif[kCGImagePropertyExifDateTimeOriginal] as? String)
            ?? Self.parseExifDate(exif[kCGImagePropertyExifDateTimeDigitized] as? String)
            ?? Self.parseExifDate(tiff[kCGImagePropertyTIFFDateTime] as? String)
        camera = Self.cameraName(make: tiff[kCGImagePropertyTIFFMake] as? String,
                                 model: tiff[kCGImagePropertyTIFFModel] as? String)
        lens = Self.clean(exif[kCGImagePropertyExifLensModel] as? String)
            ?? Self.clean(aux[kCGImagePropertyExifAuxLensModel] as? String)
        aperture = Self.positive(exif[kCGImagePropertyExifFNumber])
        exposureTime = Self.positive(exif[kCGImagePropertyExifExposureTime])
        focalLength = Self.positive(exif[kCGImagePropertyExifFocalLength])
        if let values = exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber], let first = values.first,
           first.intValue > 0 {
            iso = first.intValue
        }
    }

    /// Reads a file's metadata (cheap: no pixels are decoded).
    static func read(url: URL) -> PhotoMetadata {
        let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map(Int64.init)
        var properties: [CFString: Any] = [:]
        if let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
           CGImageSourceGetCount(source) > 0 {
            properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        }
        return PhotoMetadata(url: url, properties: properties, fileSize: fileSize)
    }

    // MARK: Overlay text

    /// The overlay's lines; missing facts are left out, empty lines dropped.
    func overlayLines(locale: Locale = .current, timeZone: TimeZone = .current) -> [String] {
        let fileLine = [
            fileSize.map { Self.formatFileSize($0, locale: locale) },
            format.isEmpty ? nil : format,
            pixelSize.map { "\(Int($0.width)) × \(Int($0.height))" },
        ]
        let shotLine = [
            aperture.map(Self.formatAperture),
            exposureTime.map { Self.formatExposure($0, locale: locale) },
            iso.map { "ISO \($0)" },
            focalLength.map { Self.formatFocalLength($0, locale: locale) },
        ]
        let lines = [
            fileName,
            Self.join(fileLine),
            dateTaken.flatMap { Self.formatDate($0, locale: locale, timeZone: timeZone) },
            Self.join([camera, lens]),
            Self.join(shotLine),
        ]
        return lines.compactMap { $0 }.filter { !$0.isEmpty }
    }

    private static func join(_ parts: [String?]) -> String? {
        let present = parts.compactMap { $0 }.filter { !$0.isEmpty }
        return present.isEmpty ? nil : present.joined(separator: " · ")
    }

    // MARK: Formatting

    static func formatName(forExtension ext: String) -> String {
        let upper = ext.uppercased()
        switch upper {
        case "JPG", "JPE": return "JPEG"
        case "TIF": return "TIFF"
        default: return upper
        }
    }

    static func formatFileSize(_ bytes: Int64, locale: Locale) -> String {
        bytes.formatted(.byteCount(style: .file).locale(locale))
    }

    /// f/8, f/5.6, f/1.4
    static func formatAperture(_ f: Double) -> String {
        let rounded = (f * 10).rounded() / 10
        return rounded == rounded.rounded()
            ? "f/\(Int(rounded))"
            : "f/\(String(format: "%.1f", rounded))"
    }

    /// 1/250 s, 1/3 s, 0,4 s, 2 s, 2,5 s, 30 s
    static func formatExposure(_ seconds: Double, locale: Locale) -> String {
        if seconds >= 1 || ((1 / seconds) < 4 && abs((1 / seconds) - (1 / seconds).rounded()) > 0.05) {
            return "\(decimal(seconds, locale: locale)) s"
        }
        return "1/\(Int((1 / seconds).rounded())) s"
    }

    /// 50 mm, 5,7 mm (phones)
    static func formatFocalLength(_ mm: Double, locale: Locale) -> String {
        "\(decimal(mm, locale: locale)) mm"
    }

    private static func decimal(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    static func formatDate(_ components: DateComponents, locale: Locale, timeZone: TimeZone) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let date = calendar.date(from: components) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("ddMMyyyyHHmmss")
        return formatter.string(from: date)
    }

    /// "2026:10:12 14:32:05" → date components. Zeros ("0000:00:00 …") mean unknown.
    static func parseExifDate(_ text: String?) -> DateComponents? {
        guard let text else { return nil }
        let numbers = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard numbers.count >= 6, numbers[0] > 0, (1...12).contains(numbers[1]), (1...31).contains(numbers[2])
        else { return nil }
        return DateComponents(year: numbers[0], month: numbers[1], day: numbers[2],
                              hour: numbers[3], minute: numbers[4], second: numbers[5])
    }

    /// "NIKON CORPORATION" + "NIKON Z 6_2" → "NIKON Z 6_2"; "SONY" + "ILCE-7M4" → "SONY ILCE-7M4".
    static func cameraName(make: String?, model: String?) -> String? {
        let model = clean(model)
        let brand = clean(make)?.split(separator: " ").first.map(String.init)
        switch (brand, model) {
        case let (brand?, model?):
            return model.lowercased().hasPrefix(brand.lowercased()) ? model : "\(brand) \(model)"
        case let (nil, model?): return model
        case let (brand?, nil): return brand
        default: return nil
        }
    }

    private static func clean(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func positive(_ value: Any?) -> Double? {
        guard let number = (value as? NSNumber)?.doubleValue, number > 0, number.isFinite else { return nil }
        return number
    }
}
