import CoreGraphics
import Foundation

/// How the photo is laid out on the sheet: the choices in ImagePir's part of the print panel.
struct PrintSettings: Codable, Equatable {
    enum Scaling: String, Codable, CaseIterable {
        /// The whole photo, as large as possible.
        case fit
        /// The whole area covered, cropping what sticks out.
        case fill
        /// `percent` of the fitted size.
        case custom
    }

    enum Border: String, Codable, CaseIterable {
        /// Up to the edge of the sheet; needs a borderless paper size.
        case borderless
        /// As small as the printer allows.
        case minimum
        /// `borderMillimeters` on every side.
        case custom
    }

    /// Where the photo sits in the printable area; also which part a crop keeps.
    enum Alignment: Int, Codable, CaseIterable {
        case start = -1, center = 0, end = 1

        /// 0, ½ or 1: the share of the free space left before the photo.
        var fraction: CGFloat { CGFloat(rawValue + 1) / 2 }
    }

    static let percentRange = 10.0...400.0
    static let borderRange = 0.0...50.0

    var scaling = Scaling.fit
    var percent = 100.0
    var border = Border.minimum
    var borderMillimeters = 10.0
    /// Left to right.
    var horizontal = Alignment.center
    /// Top to bottom.
    var vertical = Alignment.center
}

/// Where a photo goes on a sheet. In points, origin at the bottom left of the sheet.
struct PrintLayout: Equatable {
    static let pointsPerMillimeter = 72 / 25.4
    /// Below this many pixels per inch a print looks soft at reading distance.
    static let lowResolution = 150.0

    /// The part of the sheet the photo may cover.
    let area: CGRect
    /// The whole photo; may stick out of `area`, which crops it.
    let photo: CGRect
    /// Photo pixels per printed inch.
    let pixelsPerInch: Double

    /// The part of the photo that ends up on paper.
    var printed: CGRect { photo.intersection(area) }

    /// `imageable` is the area the printer can mark, in the same coordinates as the sheet.
    /// nil if there is nothing to lay out.
    init?(imagePixelSize: CGSize, paperSize: CGSize, imageable: CGRect, settings: PrintSettings) {
        let paper = CGRect(origin: .zero, size: paperSize)
        // Borderless paper may have an imageable area larger than the sheet.
        let printable = imageable.intersection(paper)
        guard imagePixelSize.width > 0, imagePixelSize.height > 0,
              printable.width > 0, printable.height > 0 else { return nil }

        var area = printable
        if settings.border == .custom {
            let inset = max(settings.borderMillimeters, 0) * Self.pointsPerMillimeter
            // Never outside what the printer can mark; ignored when it leaves no room.
            let inner = paper.insetBy(dx: min(inset, paper.width / 2), dy: min(inset, paper.height / 2))
                .intersection(printable)
            if inner.width >= 1, inner.height >= 1 { area = inner }
        }

        let widthRatio = area.width / imagePixelSize.width
        let heightRatio = area.height / imagePixelSize.height
        let pointsPerPixel = switch settings.scaling {
        case .fit: min(widthRatio, heightRatio)
        case .fill: max(widthRatio, heightRatio)
        case .custom: min(widthRatio, heightRatio) * settings.percent.clamped(to: PrintSettings.percentRange) / 100
        }
        let size = CGSize(width: imagePixelSize.width * pointsPerPixel, height: imagePixelSize.height * pointsPerPixel)
        self.area = area
        photo = CGRect(x: area.minX + (area.width - size.width) * settings.horizontal.fraction,
                       y: area.minY + (area.height - size.height) * (1 - settings.vertical.fraction),
                       width: size.width, height: size.height)
        pixelsPerInch = 72 / pointsPerPixel
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double { min(max(self, range.lowerBound), range.upperBound) }
}
