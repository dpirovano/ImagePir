import AppKit
import QuartzCore

/// Black full-window canvas that draws one image fitted to the screen.
///
/// Mouse: hold the left button to view at 100% around the point clicked, move to pan
/// across the whole image, turn the wheel while holding to change the zoom, release
/// to go back to fit. The wheel alone moves to the next/previous image.
@MainActor
final class ImageCanvasView: NSView {
    let imageLayer = CALayer()  // internal for tests
    private let messageField = NSTextField(labelWithString: "")
    private var loaded: LoadedImage?
    private var fullResolution: CGImage?

    /// nil when fitted; otherwise the zoom while the mouse button is held (1 = 100%).
    private var zoom: CGFloat?
    private var cursor: CGPoint = .zero
    private var scrollAccumulator: CGFloat = 0
    private var scrollGestureConsumed = false

    static let maxZoom: CGFloat = 8

    /// Key presses not handled by the canvas are forwarded here.
    var onKeyDown: ((NSEvent) -> Bool)?
    /// The wheel asked for the next (`true`) or previous (`false`) image.
    var onNavigate: ((Bool) -> Void)?
    /// The user started zooming and the full-resolution image isn't there yet.
    var onNeedFullResolution: (() -> Void)?
    /// The mouse moved (button up), in canvas coordinates.
    var onMouseMoved: ((CGPoint) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layerContentsRedrawPolicy = .never

        imageLayer.contentsGravity = .resize
        imageLayer.minificationFilter = .trilinear
        imageLayer.magnificationFilter = .linear
        imageLayer.actions = ["contents": NSNull()]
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
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Pixel density of the screen the canvas is on (2 on Retina).
    var backingScale: CGFloat { window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }

    /// Longest side, in pixels, an image needs to fill this canvas.
    var maxDisplayPixelSize: Int {
        let size = bounds.size == .zero ? (NSScreen.main?.frame.size ?? CGSize(width: 1920, height: 1080)) : bounds.size
        return Int((max(size.width, size.height) * backingScale).rounded(.up))
    }

    var isZoomed: Bool { zoom != nil }

    // MARK: Content

    func show(_ image: LoadedImage) {
        loaded = image
        fullResolution = image.isDownsampled ? nil : image.image
        zoom = nil
        messageField.isHidden = true
        imageLayer.contents = image.image
        imageLayer.magnificationFilter = .linear
        imageLayer.isHidden = false
        setImageFrame(fitRect, animated: false)
    }

    /// Swaps in a better screen-sized decode of the same photo, keeping any zoom in progress.
    func replaceFitted(_ image: LoadedImage) {
        guard loaded != nil else { return show(image) }
        loaded = image
        if !image.isDownsampled { fullResolution = image.image }
        // While zoomed, keep the full-resolution image if there is one.
        if zoom == nil || fullResolution == nil { imageLayer.contents = image.image }
    }

    /// Supplies the full-size decode of the image currently shown (ignored if it changed).
    func setFullResolution(_ image: CGImage, for owner: LoadedImage) {
        guard let loaded, loaded.image === owner.image else { return }
        fullResolution = image
        if zoom != nil { imageLayer.contents = image }
    }

    func showMessage(_ text: String) {
        loaded = nil
        fullResolution = nil
        zoom = nil
        imageLayer.contents = nil
        imageLayer.isHidden = true
        messageField.stringValue = text
        messageField.isHidden = false
    }

    // MARK: Layout

    private var fitRect: CGRect {
        guard let loaded else { return .zero }
        return CanvasGeometry.fitRect(imagePixelSize: loaded.originalPixelSize, in: bounds, backingScale: backingScale)
    }

    /// Smallest zoom the wheel can reach: the fitted size (or 100% for small images).
    private var minZoom: CGFloat {
        guard let loaded, loaded.originalPixelSize.width > 0 else { return 1 }
        return min(fitRect.width * backingScale / loaded.originalPixelSize.width, 1)
    }

    override func layout() {
        super.layout()
        updateFrame(animated: false)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        imageLayer.contentsScale = backingScale
        updateFrame(animated: false)
    }

    private func updateFrame(animated: Bool) {
        guard let loaded else { return }
        guard let zoom else {
            setImageFrame(fitRect, animated: animated)
            return
        }
        let size = CanvasGeometry.zoomedSize(
            imagePixelSize: loaded.originalPixelSize, zoom: zoom, backingScale: backingScale)
        let rect = CanvasGeometry.zoomedRect(
            fitRect: fitRect, zoomedSize: size, cursor: cursor, bounds: bounds, backingScale: backingScale)
        setImageFrame(rect, animated: animated)
    }

    private func setImageFrame(_ rect: CGRect, animated: Bool, completion: (() -> Void)? = nil) {
        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(0.14)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        } else {
            CATransaction.setDisableActions(true)
        }
        CATransaction.setCompletionBlock(completion)
        imageLayer.frame = rect
        CATransaction.commit()
    }

    // MARK: Mouse

    override func mouseMoved(with event: NSEvent) {
        onMouseMoved?(convert(event.locationInWindow, from: nil))
    }

    override func mouseDown(with event: NSEvent) {
        guard loaded != nil else { return }
        cursor = convert(event.locationInWindow, from: nil)
        zoom = 1
        if let fullResolution {
            imageLayer.contents = fullResolution
        } else {
            onNeedFullResolution?()
        }
        updateMagnificationFilter()
        updateFrame(animated: false)
    }

    override func mouseDragged(with event: NSEvent) {
        guard zoom != nil else { return }
        cursor = convert(event.locationInWindow, from: nil)
        updateFrame(animated: false)
    }

    override func mouseUp(with event: NSEvent) {
        guard zoom != nil, let loaded else { return }
        zoom = nil
        let fitted = loaded.image
        setImageFrame(fitRect, animated: true) { [weak self] in
            // Back to the screen-sized image once the shrink animation is over.
            MainActor.assumeIsolated {
                guard let self, self.zoom == nil, self.loaded?.image === fitted else { return }
                self.imageLayer.contents = fitted
                self.imageLayer.magnificationFilter = .linear
            }
        }
    }

    override func scrollWheel(with event: NSEvent) {
        var delta = event.scrollingDeltaY
        if event.isDirectionInvertedFromDevice { delta = -delta } // physical direction: > 0 = wheel up / away
        if zoom != nil {
            zoomByWheel(delta: delta, precise: event.hasPreciseScrollingDeltas)
        } else {
            navigateByWheel(event, delta: delta)
        }
    }

    private func zoomByWheel(delta: CGFloat, precise: Bool) {
        guard let current = zoom, delta != 0 else { return }
        let factor = exp(delta * (precise ? 0.01 : 0.1))
        zoom = min(max(current * factor, minZoom), Self.maxZoom)
        updateMagnificationFilter()
        updateFrame(animated: false)
    }

    /// One wheel notch, or one trackpad swipe, moves by one image; inertia is ignored.
    private func navigateByWheel(_ event: NSEvent, delta: CGFloat) {
        guard event.momentumPhase.isEmpty else { return }
        if !event.hasPreciseScrollingDeltas {
            if delta != 0 { onNavigate?(delta < 0) }
            return
        }
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            scrollAccumulator = 0
            scrollGestureConsumed = false
        }
        guard !scrollGestureConsumed else { return }
        scrollAccumulator += delta
        if abs(scrollAccumulator) > 40 {
            onNavigate?(scrollAccumulator < 0)
            scrollGestureConsumed = true
        }
    }

    /// Smooth up to 200%, crisp pixels beyond (for checking focus).
    private func updateMagnificationFilter() {
        imageLayer.magnificationFilter = (zoom ?? 1) >= 2 ? .nearest : .linear
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        if onKeyDown?(event) != true { super.keyDown(with: event) }
    }
}
