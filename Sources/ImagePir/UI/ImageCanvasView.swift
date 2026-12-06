import AppKit
import QuartzCore

/// Black full-window canvas that draws one image, fitted to the screen.
@MainActor
final class ImageCanvasView: NSView {
    private let imageLayer = CALayer()
    private let messageField = NSTextField(labelWithString: "")
    private var loaded: LoadedImage?

    /// Key presses not handled by the canvas are forwarded here.
    var onKeyDown: ((NSEvent) -> Bool)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layerContentsRedrawPolicy = .never

        imageLayer.contentsGravity = .resize
        imageLayer.minificationFilter = .trilinear
        imageLayer.magnificationFilter = .linear
        imageLayer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer?.addSublayer(imageLayer)

        messageField.textColor = NSColor(white: 0.7, alpha: 1)
        messageField.font = .systemFont(ofSize: 15)
        messageField.alignment = .center
        messageField.translatesAutoresizingMaskIntoConstraints = false
        messageField.isHidden = true
        addSubview(messageField)
        NSLayoutConstraint.activate([
            messageField.centerXAnchor.constraint(equalTo: centerXAnchor),
            messageField.centerYAnchor.constraint(equalTo: centerYAnchor),
            messageField.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -80),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }

    /// Pixel density of the screen the canvas is on (2 on Retina).
    var backingScale: CGFloat { window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }

    /// Longest side, in pixels, an image needs to fill this canvas.
    var maxDisplayPixelSize: Int {
        let size = bounds.size == .zero ? (NSScreen.main?.frame.size ?? CGSize(width: 1920, height: 1080)) : bounds.size
        return Int((max(size.width, size.height) * backingScale).rounded(.up))
    }

    func show(_ image: LoadedImage) {
        loaded = image
        messageField.isHidden = true
        imageLayer.contents = image.image
        imageLayer.isHidden = false
        layoutImage()
    }

    func showMessage(_ text: String) {
        loaded = nil
        imageLayer.contents = nil
        imageLayer.isHidden = true
        messageField.stringValue = text
        messageField.isHidden = false
    }

    override func layout() {
        super.layout()
        layoutImage()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        imageLayer.contentsScale = backingScale
        layoutImage()
    }

    private func layoutImage() {
        guard let loaded else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.frame = CanvasGeometry.fitRect(
            imagePixelSize: loaded.originalPixelSize, in: bounds, backingScale: backingScale)
        CATransaction.commit()
    }

    override func keyDown(with event: NSEvent) {
        if onKeyDown?(event) != true { super.keyDown(with: event) }
    }
}
