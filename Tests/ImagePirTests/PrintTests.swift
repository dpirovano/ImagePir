import AppKit
import Foundation
import Testing
@testable import ImagePir

@Suite struct PrintLayoutTests {
    // A 600×800 pt sheet with 10 pt side margins and 20 pt at the top and bottom.
    let paper = CGSize(width: 600, height: 800)
    let imageable = CGRect(x: 10, y: 20, width: 580, height: 760)
    let landscapePhoto = CGSize(width: 3000, height: 2000)

    private func layout(_ photo: CGSize? = nil, imageable: CGRect? = nil,
                        _ change: (inout PrintSettings) -> Void = { _ in }) throws -> PrintLayout {
        var settings = PrintSettings()
        change(&settings)
        return try #require(PrintLayout(imagePixelSize: photo ?? landscapePhoto, paperSize: paper,
                                        imageable: imageable ?? self.imageable, settings: settings))
    }

    private func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.01 && abs(a.minY - b.minY) < 0.01
            && abs(a.width - b.width) < 0.01 && abs(a.height - b.height) < 0.01
    }

    @Test func fitShowsTheWholePhotoCentered() throws {
        let result = try layout()
        #expect(close(result.photo, CGRect(x: 10, y: 400 - 580 / 3.0, width: 580, height: 580 * 2 / 3.0)))
        #expect(close(result.printed, result.photo))
    }

    @Test func fitPortraitPhotoOnLandscapeSheet() throws {
        let result = try #require(PrintLayout(
            imagePixelSize: CGSize(width: 2000, height: 3000), paperSize: CGSize(width: 800, height: 600),
            imageable: CGRect(x: 0, y: 0, width: 800, height: 600), settings: PrintSettings()))
        #expect(close(result.photo, CGRect(x: 200, y: 0, width: 400, height: 600)))
    }

    @Test func fillCoversTheAreaAndCropsTheRest() throws {
        let result = try layout { $0.scaling = .fill }
        #expect(close(result.printed, imageable))
        #expect(abs(result.photo.width - 1140) < 0.01)
        #expect(abs(result.photo.midX - 300) < 0.01)
    }

    @Test func customScaleIsRelativeToFitAndLimited() throws {
        #expect(abs(try layout { $0.scaling = .custom; $0.percent = 50 }.photo.width - 290) < 0.01)
        #expect(abs(try layout { $0.scaling = .custom; $0.percent = 0 }.photo.width - 58) < 0.01)
        #expect(abs(try layout { $0.scaling = .fit; $0.percent = 50 }.photo.width - 580) < 0.01)
    }

    @Test func positionsUseTheFreeSpace() throws {
        let topLeft = try layout { $0.scaling = .custom; $0.percent = 50; $0.horizontal = .start; $0.vertical = .start }
        #expect(abs(topLeft.photo.minX - imageable.minX) < 0.01)
        #expect(abs(topLeft.photo.maxY - imageable.maxY) < 0.01)
        let bottomRight = try layout { $0.scaling = .custom; $0.percent = 50; $0.horizontal = .end; $0.vertical = .end }
        #expect(abs(bottomRight.photo.maxX - imageable.maxX) < 0.01)
        #expect(abs(bottomRight.photo.minY - imageable.minY) < 0.01)
    }

    @Test func customBordersStayInsideThePrintableArea() throws {
        let wide = try layout { $0.border = .custom; $0.borderMillimeters = 25.4 }
        #expect(close(wide.area, CGRect(x: 72, y: 72, width: 456, height: 656)))
        let narrow = try layout { $0.border = .custom; $0.borderMillimeters = 0 }
        #expect(close(narrow.area, imageable))
        // Larger than the sheet: ignored rather than leaving nothing to print.
        let impossible = try layout { $0.border = .custom; $0.borderMillimeters = 500 }
        #expect(close(impossible.area, imageable))
    }

    @Test func borderlessAreaIsTheSheetEvenIfTheDriverGoesBeyond() throws {
        let result = try layout(imageable: CGRect(x: -5, y: -5, width: 610, height: 810)) {
            $0.border = .borderless
            $0.scaling = .fill
        }
        #expect(close(result.printed, CGRect(origin: .zero, size: paper)))
    }

    @Test func resolutionIsPixelsPerPrintedInch() throws {
        #expect(abs(try layout(CGSize(width: 580, height: 580)).pixelsPerInch - 72) < 0.01)
        #expect(abs(try layout(CGSize(width: 5800, height: 5800)).pixelsPerInch - 720) < 0.01)
    }

    @Test func degenerateInputs() {
        #expect(PrintLayout(imagePixelSize: .zero, paperSize: paper, imageable: imageable, settings: PrintSettings()) == nil)
        #expect(PrintLayout(imagePixelSize: landscapePhoto, paperSize: .zero, imageable: .zero, settings: PrintSettings()) == nil)
    }
}

@MainActor
@Suite(.serialized) struct PrintingTests {
    private func image(width: Int, height: Int, red: CGFloat, blue: CGFloat) throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: red, green: 0, blue: blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try #require(context.makeImage())
    }

    @Test func settingsSurviveSavingAndPresets() throws {
        let name = "ImagePirTests.print.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(PrintController.loadSettings(from: defaults) == PrintSettings())
        let settings = PrintSettings(scaling: .custom, percent: 42, border: .custom, borderMillimeters: 7,
                                     horizontal: .end, vertical: .start)
        PrintController.save(settings, to: defaults)
        #expect(PrintController.loadSettings(from: defaults) == settings)
        #expect(PrintOptionsController.decode(try #require(PrintOptionsController.encode(settings))) == settings)
        #expect(PrintOptionsController.decode("junk") == nil)
    }

    /// Prints to a PDF file, with no panel and no printer involved.
    @Test func printsOnePageWithThePhotoInPlace() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePir-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let info = PrintController.makePrintInfo(landscape: true)
        #expect(info.orientation == .landscape)
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        let settings = PrintSettings(scaling: .custom, percent: 50, horizontal: .start, vertical: .start)
        let full = try image(width: 1200, height: 800, red: 1, blue: 0)
        let options = PrintOptionsController(settings: settings, imagePixelSize: CGSize(width: 1200, height: 800))
        let operation = PrintController.makeOperation(
            title: "Test", preview: try image(width: 120, height: 80, red: 0, blue: 1), full: full, info: info, options: options)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        #expect(operation.run())

        let pdf = try #require(CGPDFDocument(url as CFURL))
        #expect(pdf.numberOfPages == 1)
        let page = try #require(pdf.page(at: 1))
        let paper = info.paperSize
        // The PDF page may be a portrait sheet with a rotation.
        let box = page.getBoxRect(.mediaBox)
        #expect(abs(max(box.width, box.height) - paper.width) < 1.5)
        #expect(abs(min(box.width, box.height) - paper.height) < 1.5)

        let width = Int(paper.width), height = Int(paper.height)
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.concatenate(page.getDrawingTransform(.mediaBox, rect: CGRect(x: 0, y: 0, width: width, height: height),
                                                     rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        /// "photo" (the full-size image, red), "preview" (blue) or "paper", at a point from the bottom left.
        func content(_ point: CGPoint) -> String {
            let pixel = pixels + (height - 1 - Int(point.y)) * width * 4 + Int(point.x) * 4
            if pixel[0] > 200, pixel[1] < 90 { return "photo" }
            return pixel[2] > 200 && pixel[1] < 90 ? "preview" : "paper"
        }
        let layout = try #require(PrintLayout(imagePixelSize: CGSize(width: 1200, height: 800), paperSize: paper,
                                              imageable: info.imageablePageBounds, settings: settings))
        let photo = layout.photo
        #expect(content(CGPoint(x: photo.midX, y: photo.midY)) == "photo")
        #expect(content(CGPoint(x: photo.minX + 4, y: photo.maxY - 4)) == "photo")
        #expect(content(CGPoint(x: photo.maxX - 4, y: photo.minY + 4)) == "photo")
        #expect(content(CGPoint(x: photo.maxX + 4, y: photo.midY)) == "paper")
        #expect(content(CGPoint(x: photo.midX, y: photo.minY - 4)) == "paper")
    }

    /// A borderless, filled page saved as PDF has the photo right up to its four corners.
    @Test func borderlessPageIsCoveredToTheEdges() throws {
        for name in NSPrinter.printerNames {
            guard let printer = NSPrinter(name: name) else { continue }
            let info = PrintController.makePrintInfo(landscape: true, printer: printer)
            guard let borderless = PrintPaper.variant(of: info, borderless: true) else { continue }
            PrintPaper.select(borderless, in: info)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePir-\(UUID().uuidString).pdf")
            defer { try? FileManager.default.removeItem(at: url) }
            info.jobDisposition = .save
            info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
            let photo = try image(width: 1200, height: 800, red: 1, blue: 0)
            let options = PrintOptionsController(settings: PrintSettings(scaling: .fill, border: .borderless),
                                                 imagePixelSize: CGSize(width: 1200, height: 800))
            let operation = PrintController.makeOperation(title: "Test", preview: photo, full: photo, info: info, options: options)
            operation.showsPrintPanel = false
            operation.showsProgressPanel = false
            #expect(operation.run())

            let page = try #require(CGPDFDocument(url as CFURL)?.page(at: 1))
            let box = page.getBoxRect(.mediaBox)
            let width = Int(box.width), height = Int(box.height)
            let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                                 space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(.white)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.drawPDFPage(page)
            let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
            for x in [2, width - 3] {
                for y in [2, height - 3] {
                    #expect(pixels[(y * width + x) * 4 + 1] < 90, "\(name): corner \(x), \(y)")
                }
            }
        }
    }

    /// Runs on whatever printers the Mac has; does nothing where none prints borderless.
    @Test func borderlessPaperIsSelectedAndSurvivesACopy() {
        for name in NSPrinter.printerNames {
            guard let printer = NSPrinter(name: name) else { continue }
            let info = PrintController.makePrintInfo(landscape: true, printer: printer)
            guard let borderless = PrintPaper.variant(of: info, borderless: true) else { continue }
            PrintPaper.select(borderless, in: info)
            guard let copy = info.copy() as? NSPrintInfo else { continue }
            #expect(PrintPaper.current(in: copy)?.id == borderless.id)
            #expect(copy.orientation == .landscape)
            #expect(copy.imageablePageBounds.contains(CGRect(origin: .zero, size: copy.paperSize).insetBy(dx: 0.1, dy: 0.1)))
        }
    }

    /// Choosing borders in ImagePir's section changes the paper, and the other way round.
    @Test func bordersAndPaperStayInStep() {
        for name in NSPrinter.printerNames {
            guard let printer = NSPrinter(name: name) else { continue }
            let info = PrintController.makePrintInfo(landscape: false, printer: printer)
            let options = PrintOptionsController(settings: PrintSettings(border: .borderless),
                                                 imagePixelSize: CGSize(width: 300, height: 200))
            options.representedObject = info
            let model = options.model
            guard model.canPrintBorderless else {
                #expect(model.settings.border == .minimum, "\(name)")
                continue
            }
            #expect(PrintPaper.current(in: info)?.isBorderless == true, "\(name)")
            guard let bordered = PrintPaper.variant(of: info, borderless: false) else { continue }
            model.settings.border = .custom
            #expect(PrintPaper.current(in: info)?.id == bordered.id, "\(name)")
            model.settings.border = .borderless
            #expect(PrintPaper.current(in: info)?.isBorderless == true, "\(name)")
            PrintPaper.select(bordered, in: info)
            options.printInfoChanged()
            #expect(model.settings.border == .minimum, "\(name)")
        }
    }
}
