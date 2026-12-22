import AppKit

/// Prints one photo through the macOS print panel, which brings every option of the
/// printer's driver; ImagePir adds its own section for the layout.
@MainActor
final class PrintController: NSObject {
    private static let settingsKey = "PrintSettings"

    /// Printer and paper of the last print, kept until ImagePir quits.
    private var lastPrinter: NSPrinter?
    private var lastPaper: String?
    private var options: PrintOptionsController?
    private var completion: (() -> Void)?

    /// True while the panel is open or the job is being prepared.
    var isPrinting: Bool { options != nil }

    /// Opens the print panel on `window`. `completion` runs when it is over, printed or not
    /// (macOS reports print errors itself).
    func print(title: String, preview: CGImage, full: CGImage, on window: NSWindow, completion: @escaping () -> Void) {
        guard !isPrinting else { return }
        let info = Self.makePrintInfo(landscape: full.width > full.height, printer: lastPrinter, paper: lastPaper)
        let options = PrintOptionsController(
            settings: Self.loadSettings(), imagePixelSize: CGSize(width: full.width, height: full.height))
        let operation = Self.makeOperation(title: title, preview: preview, full: full, info: info, options: options)
        self.options = options
        self.completion = completion
        operation.runModal(for: window, delegate: self,
                           didRun: #selector(printOperationDidRun(_:success:contextInfo:)), contextInfo: nil)
    }

    @objc private func printOperationDidRun(_ operation: NSPrintOperation, success: Bool,
                                            contextInfo: UnsafeMutableRawPointer?) {
        if success, let options {
            Self.save(options.model.settings)
            lastPrinter = operation.printInfo.printer
            lastPaper = PrintPaper.current(in: operation.printInfo)?.id
        }
        options = nil
        let completion = completion
        self.completion = nil
        completion?()
    }

    // MARK: Building blocks

    static func makePrintInfo(landscape: Bool, printer: NSPrinter? = nil, paper: String? = nil) -> NSPrintInfo {
        let info = NSPrintInfo()
        if let printer { info.printer = printer }
        if let paper { PrintPaper.select(id: paper, in: info) }
        info.orientation = landscape ? .landscape : .portrait
        info.horizontalPagination = .clip
        info.verticalPagination = .clip
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        PrintPaper.removeMargins(from: info)
        return info
    }

    static func makeOperation(title: String, preview: CGImage, full: CGImage, info: NSPrintInfo,
                              options: PrintOptionsController) -> NSPrintOperation {
        let view = PhotoPrintView(preview: preview, full: full) { [model = options.model] in model.settings }
        view.setFrameSize(info.paperSize)
        // Later: macOS is in the middle of laying out the page.
        view.onPageSetup = { [weak options] in DispatchQueue.main.async { options?.printInfoChanged() } }
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.jobTitle = title
        let panel = operation.printPanel
        // No system scaling: it would multiply the one chosen in ImagePir's section.
        panel.options = [.showsCopies, .showsPaperSize, .showsOrientation, .showsPreview]
        panel.jobStyleHint = .photo
        panel.addAccessoryController(options)
        return operation
    }

    // MARK: Remembered settings

    static func loadSettings(from defaults: UserDefaults = .standard) -> PrintSettings {
        defaults.data(forKey: settingsKey).flatMap { try? JSONDecoder().decode(PrintSettings.self, from: $0) }
            ?? PrintSettings()
    }

    static func save(_ settings: PrintSettings, to defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(settings), forKey: settingsKey)
    }
}
