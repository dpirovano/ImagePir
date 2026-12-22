import AppKit

/// The printed page: one sheet with the photo laid out by `PrintLayout`.
final class PhotoPrintView: NSView {
    private let preview: CGImage
    private let full: CGImage
    private let settings: () -> PrintSettings
    /// Called when macOS lays the page out again: printer, paper, orientation or preset
    /// may have changed (the panel has no other reliable notification for all of them).
    var onPageSetup: (() -> Void)?

    /// `preview` is drawn in the panel, `full` on paper.
    init(preview: CGImage, full: CGImage, settings: @escaping () -> PrintSettings) {
        self.preview = preview
        self.full = full
        self.settings = settings
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        range.pointee = NSRange(location: 1, length: 1)
        if let info = NSPrintOperation.current?.printInfo { setFrameSize(info.paperSize) }
        onPageSetup?()
        return true
    }

    override func rectForPage(_ page: Int) -> NSRect { bounds }

    override func locationOfPrintRect(_ rect: NSRect) -> NSPoint { .zero }

    override func draw(_ dirtyRect: NSRect) {
        guard let operation = NSPrintOperation.current, let context = NSGraphicsContext.current?.cgContext,
              let layout = PrintLayout(
                  imagePixelSize: CGSize(width: full.width, height: full.height),
                  paperSize: operation.printInfo.paperSize,
                  imageable: operation.printInfo.imageablePageBounds, settings: settings())
        else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: layout.area)
        context.interpolationQuality = .high
        context.draw(operation.preferredRenderingQuality == .responsive ? preview : full, in: layout.photo)
    }
}
