import Foundation
import ImageIO
import UniformTypeIdentifiers

struct MetadataRow: Hashable, Sendable {
    let label: String
    let value: String
}

/// A titled group of rows in the EXIF panel. Raw sections hold every tag as stored.
struct MetadataSection: Hashable, Sendable, Identifiable {
    let title: String
    let rows: [MetadataRow]
    var isRaw = false
    var id: String { (isRaw ? "raw:" : "") + title }
}

/// File-system facts about a photo.
struct FileInfo: Sendable {
    var size: Int64?
    var created: Date?
    var modified: Date?
    var typeDescription: String?

    static func read(_ url: URL) -> FileInfo {
        var url = url
        url.removeAllCachedResourceValues() // URLs cache attributes: the file may have changed since
        let values = try? url.resourceValues(
            forKeys: [.fileSizeKey, .creationDateKey, .contentModificationDateKey, .contentTypeKey])
        return FileInfo(size: values?.fileSize.map(Int64.init), created: values?.creationDate,
                        modified: values?.contentModificationDate,
                        typeDescription: values?.contentType?.localizedDescription)
    }
}

/// Reads everything the overlay and the EXIF panel show, in one pass (no pixels decoded).
enum MetadataReader {
    static func read(url: URL, locale: Locale = .current, timeZone: TimeZone = .current)
        -> (overlay: PhotoMetadata, sections: [MetadataSection], file: FileInfo) {
        let info = FileInfo.read(url)
        let properties = readProperties(url)
        let overlay = PhotoMetadata(url: url, properties: properties, fileSize: info.size)
        let sections = MetadataSections.build(url: url, properties: properties, file: info,
                                              locale: locale, timeZone: timeZone)
        return (overlay, sections, info)
    }

    static func readProperties(_ url: URL) -> [CFString: Any] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0 else { return [:] }
        return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
    }
}

enum MetadataSections {
    static func build(url: URL, properties: [CFString: Any], file: FileInfo,
                      locale: Locale, timeZone: TimeZone) -> [MetadataSection] {
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let aux = properties[kCGImagePropertyExifAuxDictionary] as? [CFString: Any] ?? [:]
        let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
        let iptc = properties[kCGImagePropertyIPTCDictionary] as? [CFString: Any] ?? [:]
        let photo = PhotoMetadata(url: url, properties: properties, fileSize: file.size)

        func date(_ value: Date?) -> String? {
            value.flatMap { PhotoMetadata.formatDate(Calendar.current.dateComponents(in: timeZone, from: $0),
                                                      locale: locale, timeZone: timeZone) }
        }

        var sections: [MetadataSection] = []
        func add(_ title: String, _ rows: [(String, String?)]) {
            let present = rows.compactMap { label, value in
                value.flatMap { $0.isEmpty ? nil : MetadataRow(label: label, value: $0) }
            }
            if !present.isEmpty { sections.append(MetadataSection(title: title, rows: present)) }
        }

        add(loc("File"), [
            (loc("Name"), url.lastPathComponent),
            (loc("Folder"), url.deletingLastPathComponent().path),
            (loc("Size"), file.size.map { size in
                "\(PhotoMetadata.formatFileSize(size, locale: locale)) (\(size.formatted(IntegerFormatStyle<Int64>(locale: locale))) byte)"
            }),
            (loc("Kind"), file.typeDescription),
            (loc("Created"), date(file.created)),
            (loc("Modified"), date(file.modified)),
        ])

        add(loc("Image"), [
            (loc("Pixels"), photo.pixelSize.map { size in
                let megapixels = Double(size.width * size.height / 1_000_000)
                    .formatted(.number.precision(.fractionLength(1)).locale(locale))
                return "\(Int(size.width)) × \(Int(size.height)) (\(megapixels) MP)"
            }),
            (loc("Depth"), int(properties[kCGImagePropertyDepth]).map { loc("\($0) bits per channel") }),
            (loc("Color model"), properties[kCGImagePropertyColorModel] as? String),
            (loc("Color profile"), properties[kCGImagePropertyProfileName] as? String),
            (loc("Orientation"), int(properties[kCGImagePropertyOrientation]).flatMap(orientationName)),
            (loc("Resolution"), double(properties[kCGImagePropertyDPIWidth]).map { "\(Int($0.rounded())) dpi" }),
            (loc("Software"), text(tiff[kCGImagePropertyTIFFSoftware])),
        ])

        add(loc("Capture"), [
            (loc("Date and time"), photo.dateTaken.flatMap { PhotoMetadata.formatDate($0, locale: locale, timeZone: timeZone) }),
            (loc("Camera"), photo.camera),
            (loc("Lens"), photo.lens),
            (loc("Focal length"), photo.focalLength.map { PhotoMetadata.formatFocalLength($0, locale: locale) }),
            (loc("35 mm equivalent focal length"), int(exif[kCGImagePropertyExifFocalLenIn35mmFilm]).flatMap { $0 > 0 ? "\($0) mm" : nil }),
            (loc("Aperture"), photo.aperture.map(PhotoMetadata.formatAperture)),
            (loc("Shutter speed"), photo.exposureTime.map { PhotoMetadata.formatExposure($0, locale: locale) }),
            ("ISO", photo.iso.map(String.init)),
            (loc("Exposure compensation"), double(exif[kCGImagePropertyExifExposureBiasValue]).map { exposureBias($0, locale: locale) }),
            (loc("Exposure program"), int(exif[kCGImagePropertyExifExposureProgram]).flatMap(exposureProgramName)),
            (loc("Metering"), int(exif[kCGImagePropertyExifMeteringMode]).flatMap(meteringModeName)),
            (loc("Flash"), int(exif[kCGImagePropertyExifFlash]).map { $0 & 1 == 1 ? loc("Fired") : loc("Did not fire") }),
            (loc("White balance"), int(exif[kCGImagePropertyExifWhiteBalance]).map { $0 == 0 ? loc("Auto") : loc("Manual") }),
            (loc("Body serial number"), text(exif[kCGImagePropertyExifBodySerialNumber]) ?? text(aux[kCGImagePropertyExifAuxSerialNumber])),
            (loc("Lens serial number"), text(exif[kCGImagePropertyExifLensSerialNumber]) ?? text(aux[kCGImagePropertyExifAuxLensSerialNumber])),
            (loc("Author"), text(tiff[kCGImagePropertyTIFFArtist])),
            (loc("Copyright"), text(tiff[kCGImagePropertyTIFFCopyright])),
        ])

        add(loc("Location"), [
            (loc("Latitude"), coordinate(gps[kCGImagePropertyGPSLatitude], ref: gps[kCGImagePropertyGPSLatitudeRef], locale: locale)),
            (loc("Longitude"), coordinate(gps[kCGImagePropertyGPSLongitude], ref: gps[kCGImagePropertyGPSLongitudeRef], locale: locale)),
            (loc("Altitude"), double(gps[kCGImagePropertyGPSAltitude]).map { altitude in
                let below = int(gps[kCGImagePropertyGPSAltitudeRef]) == 1
                return "\((below ? -altitude : altitude).formatted(.number.precision(.fractionLength(0)).locale(locale))) m"
            }),
        ])

        add("IPTC", [
            (loc("Title"), text(iptc[kCGImagePropertyIPTCObjectName])),
            (loc("Caption"), text(iptc[kCGImagePropertyIPTCCaptionAbstract])),
            (loc("Keywords"), list(iptc[kCGImagePropertyIPTCKeywords])),
            (loc("Author"), list(iptc[kCGImagePropertyIPTCByline])),
            (loc("City"), text(iptc[kCGImagePropertyIPTCCity])),
            (loc("Country"), text(iptc[kCGImagePropertyIPTCCountryPrimaryLocationName])),
            (loc("Copyright"), text(iptc[kCGImagePropertyIPTCCopyrightNotice])),
        ])

        return sections + rawSections(properties)
    }

    /// Every tag as stored: top-level values under "General", then one section per dictionary.
    static func rawSections(_ properties: [CFString: Any]) -> [MetadataSection] {
        var general: [MetadataRow] = []
        var groups: [MetadataSection] = []
        for (key, value) in properties.sorted(by: { ($0.key as String) < ($1.key as String) }) {
            let name = (key as String).trimmingCharacters(in: CharacterSet(charactersIn: "{}"))
            if let dictionary = value as? [CFString: Any] {
                let rows = dictionary
                    .sorted { ($0.key as String) < ($1.key as String) }
                    .map { MetadataRow(label: $0.key as String, value: describe($0.value)) }
                if !rows.isEmpty { groups.append(MetadataSection(title: name, rows: rows, isRaw: true)) }
            } else {
                general.append(MetadataRow(label: name, value: describe(value)))
            }
        }
        let head = general.isEmpty ? [] : [MetadataSection(title: loc("General"), rows: general, isRaw: true)]
        return head + groups
    }

    /// Readable text for any stored value, cut to a sensible length.
    static func describe(_ value: Any) -> String {
        let text: String
        switch value {
        case let string as String: text = string
        case let number as NSNumber: text = number.stringValue
        case let data as Data: text = "<\(data.count) byte>"
        case let array as [Any]: text = array.map(describe).joined(separator: ", ")
        case let dictionary as [AnyHashable: Any]:
            text = dictionary.map { "\($0.key): \(describe($0.value))" }.sorted().joined(separator: "; ")
        default: text = String(describing: value)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return trimmed.count > 300 ? String(trimmed.prefix(300)) + "…" : trimmed
    }

    // MARK: Value helpers

    private static func int(_ value: Any?) -> Int? { (value as? NSNumber)?.intValue }
    private static func double(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }

    private static func text(_ value: Any?) -> String? {
        guard let string = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)),
              !string.isEmpty else { return nil }
        return string
    }

    private static func list(_ value: Any?) -> String? {
        if let array = value as? [String] {
            let items = array.compactMap { text($0) }
            return items.isEmpty ? nil : items.joined(separator: ", ")
        }
        return text(value)
    }

    static func exposureBias(_ ev: Double, locale: Locale) -> String {
        let rounded = (ev * 10).rounded() / 10
        if rounded == 0 { return "0 EV" }
        let number = abs(rounded).formatted(.number.precision(.fractionLength(0...1)).locale(locale))
        return "\(rounded > 0 ? "+" : "−")\(number) EV"
    }

    /// 45.4642, "N" → "45,46420° N"
    static func coordinate(_ value: Any?, ref: Any?, locale: Locale) -> String? {
        guard let degrees = double(value) else { return nil }
        let number = degrees.formatted(.number.precision(.fractionLength(5)).locale(locale))
        let direction = text(ref).map { " \($0)" } ?? ""
        return "\(number)°\(direction)"
    }

    static func orientationName(_ value: Int) -> String? {
        switch value {
        case 1: loc("Normal")
        case 2: loc("Flipped horizontally")
        case 3: loc("Rotated 180°")
        case 4: loc("Flipped vertically")
        case 5: loc("Flipped and rotated 90° counterclockwise")
        case 6: loc("Rotated 90° clockwise")
        case 7: loc("Flipped and rotated 90° clockwise")
        case 8: loc("Rotated 90° counterclockwise")
        default: nil
        }
    }

    static func exposureProgramName(_ value: Int) -> String? {
        switch value {
        case 1: loc("Manual")
        case 2: loc("Program")
        case 3: loc("Aperture priority")
        case 4: loc("Shutter priority")
        case 5: loc("Creative")
        case 6: loc("Action")
        case 7: loc("Portrait")
        case 8: loc("Landscape")
        default: nil
        }
    }

    static func meteringModeName(_ value: Int) -> String? {
        switch value {
        case 1: loc("Average")
        case 2: loc("Center-weighted average")
        case 3: loc("Spot")
        case 4: loc("Multi-spot")
        case 5: loc("Matrix")
        case 6: loc("Partial")
        default: nil
        }
    }
}
