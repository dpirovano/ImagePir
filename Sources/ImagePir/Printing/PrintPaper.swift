import AppKit
import ApplicationServices

/// Paper sizes with and without borders. For macOS "A4" and "A4 Borderless" are two paper
/// sizes, and `NSPrintInfo.paperName` silently falls back to the one with borders: only
/// Core Printing can select the other, so all of it is kept here.
@MainActor
enum PrintPaper {
    struct Paper {
        /// The driver's name, such as "A4" or "A4.Fullbleed".
        let id: String
        let size: CGSize
        let isBorderless: Bool
        fileprivate let reference: PMPaper
    }

    /// The paper selected in `info`.
    static func current(in info: NSPrintInfo) -> Paper? {
        var paper: PMPaper?
        guard PMGetPageFormatPaper(OpaquePointer(info.pmPageFormat()), &paper) == noErr, let paper else { return nil }
        return describe(paper)
    }

    /// The paper of the same size as the selected one, with or without borders; nil if the
    /// printer has none.
    static func variant(of info: NSPrintInfo, borderless: Bool) -> Paper? {
        guard let current = current(in: info) else { return nil }
        if current.isBorderless == borderless { return current }
        let candidates = papers(for: info).filter {
            $0.isBorderless == borderless
                && abs($0.size.width - current.size.width) < 1 && abs($0.size.height - current.size.height) < 1
        }
        // Two sizes can be nearly equal: the related name wins.
        return candidates.first { baseName($0.id) == baseName(current.id) } ?? candidates.first
    }

    /// Selects `paper`, keeping the orientation.
    static func select(_ paper: Paper, in info: NSPrintInfo) {
        let orientation = info.orientation
        var format: PMPageFormat?
        guard PMCreatePageFormatWithPMPaper(&format, paper.reference) == noErr, let format else { return }
        defer { PMRelease(PMObject(format)) }
        guard PMCopyPageFormat(format, OpaquePointer(info.pmPageFormat())) == noErr else { return }
        info.updateFromPMPageFormat()
        info.orientation = orientation
        removeMargins(from: info)
    }

    /// Selects the paper with this driver name, if the printer has it.
    static func select(id: String, in info: NSPrintInfo) {
        if let paper = papers(for: info).first(where: { $0.id == id }) { select(paper, in: info) }
    }

    /// The page is the whole sheet: borders are up to `PrintLayout`.
    static func removeMargins(from info: NSPrintInfo) {
        info.topMargin = 0
        info.bottomMargin = 0
        info.leftMargin = 0
        info.rightMargin = 0
    }

    // MARK: Private

    private static func papers(for info: NSPrintInfo) -> [Paper] {
        var printer: PMPrinter?
        var list: Unmanaged<CFArray>?
        guard PMSessionGetCurrentPrinter(OpaquePointer(info.pmPrintSession()), &printer) == noErr, let printer,
              PMPrinterGetPaperList(printer, &list) == noErr, let papers = list?.takeUnretainedValue() else { return [] }
        return (0..<CFArrayGetCount(papers)).compactMap { index in
            CFArrayGetValueAtIndex(papers, index).flatMap { describe(OpaquePointer($0)) }
        }
    }

    private static func describe(_ paper: PMPaper) -> Paper? {
        var name: Unmanaged<CFString>?
        var width = 0.0, height = 0.0
        var margins = PMPaperMargins()
        guard PMPaperGetPPDPaperName(paper, &name) == noErr, let name,
              PMPaperGetWidth(paper, &width) == noErr, PMPaperGetHeight(paper, &height) == noErr,
              PMPaperGetMargins(paper, &margins) == noErr else { return nil }
        // Negative margins: the driver prints slightly past the edge.
        let isBorderless = max(margins.top, margins.left, margins.bottom, margins.right) <= 0
        return Paper(id: name.takeUnretainedValue() as String, size: CGSize(width: width, height: height),
                     isBorderless: isBorderless, reference: paper)
    }

    private static func baseName(_ id: String) -> Substring { id.prefix { $0 != "." } }
}
