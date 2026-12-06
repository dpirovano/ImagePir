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

        add("File", [
            ("Nome", url.lastPathComponent),
            ("Cartella", url.deletingLastPathComponent().path),
            ("Dimensione", file.size.map { size in
                "\(PhotoMetadata.formatFileSize(size, locale: locale)) (\(size.formatted(IntegerFormatStyle<Int64>(locale: locale))) byte)"
            }),
            ("Tipo", file.typeDescription),
            ("Creato", date(file.created)),
            ("Modificato", date(file.modified)),
        ])

        add("Immagine", [
            ("Pixel", photo.pixelSize.map { size in
                let megapixels = Double(size.width * size.height / 1_000_000)
                    .formatted(.number.precision(.fractionLength(1)).locale(locale))
                return "\(Int(size.width)) × \(Int(size.height)) (\(megapixels) MP)"
            }),
            ("Profondità", int(properties[kCGImagePropertyDepth]).map { "\($0) bit per canale" }),
            ("Modello colore", properties[kCGImagePropertyColorModel] as? String),
            ("Profilo colore", properties[kCGImagePropertyProfileName] as? String),
            ("Orientamento", int(properties[kCGImagePropertyOrientation]).flatMap(orientationName)),
            ("Risoluzione", double(properties[kCGImagePropertyDPIWidth]).map { "\(Int($0.rounded())) dpi" }),
            ("Software", text(tiff[kCGImagePropertyTIFFSoftware])),
        ])

        add("Scatto", [
            ("Data e ora", photo.dateTaken.flatMap { PhotoMetadata.formatDate($0, locale: locale, timeZone: timeZone) }),
            ("Fotocamera", photo.camera),
            ("Obiettivo", photo.lens),
            ("Lunghezza focale", photo.focalLength.map { PhotoMetadata.formatFocalLength($0, locale: locale) }),
            ("Focale equiv. 35 mm", int(exif[kCGImagePropertyExifFocalLenIn35mmFilm]).flatMap { $0 > 0 ? "\($0) mm" : nil }),
            ("Diaframma", photo.aperture.map(PhotoMetadata.formatAperture)),
            ("Tempo", photo.exposureTime.map { PhotoMetadata.formatExposure($0, locale: locale) }),
            ("ISO", photo.iso.map(String.init)),
            ("Compensazione", double(exif[kCGImagePropertyExifExposureBiasValue]).map { exposureBias($0, locale: locale) }),
            ("Programma", int(exif[kCGImagePropertyExifExposureProgram]).flatMap(exposureProgramName)),
            ("Esposimetro", int(exif[kCGImagePropertyExifMeteringMode]).flatMap(meteringModeName)),
            ("Flash", int(exif[kCGImagePropertyExifFlash]).map { $0 & 1 == 1 ? "Scattato" : "Non scattato" }),
            ("Bilanciamento bianco", int(exif[kCGImagePropertyExifWhiteBalance]).map { $0 == 0 ? "Automatico" : "Manuale" }),
            ("Matricola corpo", text(exif[kCGImagePropertyExifBodySerialNumber]) ?? text(aux[kCGImagePropertyExifAuxSerialNumber])),
            ("Matricola obiettivo", text(exif[kCGImagePropertyExifLensSerialNumber]) ?? text(aux[kCGImagePropertyExifAuxLensSerialNumber])),
            ("Autore", text(tiff[kCGImagePropertyTIFFArtist])),
            ("Copyright", text(tiff[kCGImagePropertyTIFFCopyright])),
        ])

        add("Posizione", [
            ("Latitudine", coordinate(gps[kCGImagePropertyGPSLatitude], ref: gps[kCGImagePropertyGPSLatitudeRef], locale: locale)),
            ("Longitudine", coordinate(gps[kCGImagePropertyGPSLongitude], ref: gps[kCGImagePropertyGPSLongitudeRef], locale: locale)),
            ("Altitudine", double(gps[kCGImagePropertyGPSAltitude]).map { altitude in
                let below = int(gps[kCGImagePropertyGPSAltitudeRef]) == 1
                return "\((below ? -altitude : altitude).formatted(.number.precision(.fractionLength(0)).locale(locale))) m"
            }),
        ])

        add("IPTC", [
            ("Titolo", text(iptc[kCGImagePropertyIPTCObjectName])),
            ("Didascalia", text(iptc[kCGImagePropertyIPTCCaptionAbstract])),
            ("Parole chiave", list(iptc[kCGImagePropertyIPTCKeywords])),
            ("Autore", list(iptc[kCGImagePropertyIPTCByline])),
            ("Città", text(iptc[kCGImagePropertyIPTCCity])),
            ("Paese", text(iptc[kCGImagePropertyIPTCCountryPrimaryLocationName])),
            ("Copyright", text(iptc[kCGImagePropertyIPTCCopyrightNotice])),
        ])

        return sections + rawSections(properties)
    }

    /// Every tag as stored: top-level values under "Generale", then one section per dictionary.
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
        let head = general.isEmpty ? [] : [MetadataSection(title: "Generale", rows: general, isRaw: true)]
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
        case 1: "Normale"
        case 2: "Specchiata in orizzontale"
        case 3: "Ruotata di 180°"
        case 4: "Specchiata in verticale"
        case 5: "Specchiata e ruotata di 90° antiorari"
        case 6: "Ruotata di 90° orari"
        case 7: "Specchiata e ruotata di 90° orari"
        case 8: "Ruotata di 90° antiorari"
        default: nil
        }
    }

    static func exposureProgramName(_ value: Int) -> String? {
        switch value {
        case 1: "Manuale"
        case 2: "Programma"
        case 3: "Priorità diaframma"
        case 4: "Priorità tempi"
        case 5: "Creativo"
        case 6: "Azione"
        case 7: "Ritratto"
        case 8: "Paesaggio"
        default: nil
        }
    }

    static func meteringModeName(_ value: Int) -> String? {
        switch value {
        case 1: "Media"
        case 2: "Media ponderata al centro"
        case 3: "Spot"
        case 4: "Multi-spot"
        case 5: "Matrice"
        case 6: "Parziale"
        default: nil
        }
    }
}
