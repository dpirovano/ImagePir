import AppKit
import QuartzCore

/// Black full-window canvas that draws one image fitted to the screen.
///
/// Mouse: hold the left button to view at 100% around the point clicked, move to pan
/// across the whole image, turn the wheel while holding to change the zoom, release
/// to go back to fit. The wheel alone moves to the next/previous image.
///
/// Trackpad: pinch to zoom freely around the fingers; the zoom stays, and two fingers
/// then move the image. Pinching back below the fitted size returns to fit.
@MainActor
final class ImageCanvasView: NSView {
    let imageLayer = CALayer()  // internal for tests
    private let messageField = NSTextField(labelWithString: "")
    private var loaded: LoadedImage?
    /// The displayed image at full size, once decoded.
    private(set) var fullResolution: CGImage?

    /// How the image is shown. Zoom values: 1 = 100% (one image pixel per screen pixel).
    enum ZoomState: Equatable {
        case fitted
        /// While the mouse button is held (position follows the cursor).
        case held(zoom: CGFloat)
        /// Pinch or a preset: stays until changed; `origin` is the image's bottom-left corner.
        case free(zoom: CGFloat, origin: CGPoint)
    }

    private(set) var zoomState: ZoomState = .fitted {
        didSet { if zoomLevel != oldValue.level { onZoomChanged?(zoomLevel) } }
    }
    private var cursor: CGPoint = .zero
    private var scrollAccumulator: CGFloat = 0
    private var scrollGestureConsumed = false

    static let maxZoom: CGFloat = 8

    /// While the menu or the print panel covers the photo: clicks, wheel and pinches that its views don't use
    /// travel up to the canvas, and must not move or zoom the photo.
    var ignoresGestures = false

    /// Key presses not handled by the canvas are forwarded here.
    var onKeyDown: ((NSEvent) -> Bool)?
    /// The wheel asked for the next (`true`) or previous (`false`) image.
    var onNavigate: ((Bool) -> Void)?
    /// The user started zooming and the full-resolution image isn't there yet.
    var onNeedFullResolution: (() -> Void)?
    /// The mouse moved (button up), in canvas coordinates.
    var onMouseMoved: ((CGPoint) -> Void)?
    /// The zoom changed: nil when fitted, otherwise the zoom (1 = 100%).
    var onZoomChanged: ((CGFloat?) -> Void)?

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

    var isZoomed: Bool { zoomState != .fitted }
    var isHeldZoom: Bool { if case .held = zoomState { true } else { false } }
    /// nil when fitted, otherwise the zoom (1 = 100%).
    var zoomLevel: CGFloat? { zoomState.level }

    // MARK: Content

    func show(_ image: LoadedImage) {
        loaded = image
        fullResolution = image.isDownsampled ? nil : image.image
        zoomState = .fitted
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
        if !isZoomed || fullResolution == nil { imageLayer.contents = image.image }
    }

    /// Supplies the full-size decode of the image currently shown (ignored if it changed).
    func setFullResolution(_ image: CGImage, for owner: LoadedImage) {
        guard let loaded, loaded.image === owner.image else { return }
        fullResolution = image
        if isZoomed { imageLayer.contents = image }
    }

    func showMessage(_ text: String) {
        loaded = nil
        fullResolution = nil
        zoomState = .fitted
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

    private func zoomedSize(_ zoom: CGFloat) -> CGSize {
        guard let loaded else { return .zero }
        return CanvasGeometry.zoomedSize(imagePixelSize: loaded.originalPixelSize, zoom: zoom, backingScale: backingScale)
    }

    /// Where the image is drawn in the current state (the model value, not an animation frame).
    private var targetRect: CGRect {
        switch zoomState {
        case .fitted:
            return fitRect
        case .held(let zoom):
            return CanvasGeometry.zoomedRect(
                fitRect: fitRect, zoomedSize: zoomedSize(zoom), cursor: cursor, bounds: bounds, backingScale: backingScale)
        case .free(let zoom, let origin):
            return CanvasGeometry.snap(CGRect(origin: origin, size: zoomedSize(zoom)), scale: max(backingScale, 1))
        }
    }

    private func updateFrame(animated: Bool) {
        guard loaded != nil else { return }
        if case .free(let zoom, let origin) = zoomState {
            // The canvas may have been resized: keep the image on screen.
            let clamped = CanvasGeometry.clampedOrigin(origin, size: zoomedSize(zoom), bounds: bounds)
            if clamped != origin { zoomState = .free(zoom: zoom, origin: clamped) }
        }
        setImageFrame(targetRect, animated: animated)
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
        guard loaded != nil, !ignoresGestures else { return }
        let point = convert(event.locationInWindow, from: nil)
        // Clicks that a bar or panel doesn't use travel up to here, but their mouse-up
        // doesn't: the photo would stay stuck in the held zoom.
        guard hitTest(superview.map { convert(point, to: $0) } ?? point) === self else { return }
        cursor = point
        zoomState = .held(zoom: 1)
        useFullResolution()
        updateMagnificationFilter()
        updateFrame(animated: false)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isHeldZoom else { return }
        cursor = convert(event.locationInWindow, from: nil)
        updateFrame(animated: false)
    }

    override func mouseUp(with event: NSEvent) {
        guard isHeldZoom else { return }
        returnToFit(animated: true)
    }

    override func scrollWheel(with event: NSEvent) {
        guard !ignoresGestures else { return }
        if case .free = zoomState, event.hasPreciseScrollingDeltas {
            // Two fingers move the zoomed image, following the system's scroll direction.
            scrollGestureConsumed = true // the rest of this gesture must not change photo
            pan(by: CGVector(dx: event.scrollingDeltaX, dy: -event.scrollingDeltaY))
            return
        }
        var delta = event.scrollingDeltaY
        if event.isDirectionInvertedFromDevice { delta = -delta } // physical direction: > 0 = wheel up / away
        if case .held = zoomState {
            zoomByWheel(delta: delta, precise: event.hasPreciseScrollingDeltas)
        } else {
            navigateByWheel(event, delta: delta)
        }
    }

    override func magnify(with event: NSEvent) {
        guard !isHeldZoom, !ignoresGestures else { return }
        zoom(by: 1 + event.magnification, around: convert(event.locationInWindow, from: nil))
    }

    private func zoomByWheel(delta: CGFloat, precise: Bool) {
        guard case .held(let current) = zoomState, delta != 0 else { return }
        let factor = exp(delta * (precise ? 0.01 : 0.1))
        zoomState = .held(zoom: min(max(current * factor, minZoom), Self.maxZoom))
        updateMagnificationFilter()
        updateFrame(animated: false)
    }

    // MARK: Free zoom (pinch, presets)

    /// Multiplies the zoom keeping the image point under `point` where it is; below the
    /// fitted size it goes back to fit.
    func zoom(by factor: CGFloat, around point: CGPoint) {
        guard loaded != nil, !isHeldZoom, factor > 0 else { return }
        let current = zoomLevel ?? minZoom
        let zoom = min(current * factor, Self.maxZoom)
        if zoom <= minZoom * 1.001 {
            if isZoomed { returnToFit(animated: false) }
            return
        }
        setFreeZoom(zoom, anchor: point, animated: false)
    }

    /// Moves a freely zoomed image by `delta` points (ignored otherwise).
    func pan(by delta: CGVector) {
        guard case .free(let zoom, let origin) = zoomState else { return }
        let moved = CGPoint(x: origin.x + delta.dx, y: origin.y + delta.dy)
        zoomState = .free(zoom: zoom, origin: CanvasGeometry.clampedOrigin(moved, size: zoomedSize(zoom), bounds: bounds))
        updateFrame(animated: false)
    }

    /// nil fits the image to the screen; otherwise zooms to `level` (1 = 100%) around the
    /// point now at the center of the screen.
    func setZoom(_ level: CGFloat?) {
        guard loaded != nil, !isHeldZoom else { return }
        guard let level else {
            if isZoomed { returnToFit(animated: true) }
            return
        }
        setFreeZoom(min(max(level, minZoom), Self.maxZoom), anchor: CGPoint(x: bounds.midX, y: bounds.midY), animated: true)
    }

    private func setFreeZoom(_ zoom: CGFloat, anchor: CGPoint, animated: Bool) {
        let size = zoomedSize(zoom)
        let origin = CanvasGeometry.anchoredOrigin(oldRect: targetRect, newSize: size, anchor: anchor)
        if !isZoomed { useFullResolution() }
        zoomState = .free(zoom: zoom, origin: CanvasGeometry.clampedOrigin(origin, size: size, bounds: bounds))
        updateMagnificationFilter()
        updateFrame(animated: animated)
    }

    private func useFullResolution() {
        if let fullResolution {
            imageLayer.contents = fullResolution
        } else {
            onNeedFullResolution?()
        }
    }

    private func returnToFit(animated: Bool) {
        guard let loaded else { return }
        zoomState = .fitted
        let fitted = loaded.image
        setImageFrame(fitRect, animated: animated) { [weak self] in
            // Back to the screen-sized image once the shrink animation is over.
            MainActor.assumeIsolated {
                guard let self, !self.isZoomed, self.loaded?.image === fitted else { return }
                self.imageLayer.contents = fitted
                self.imageLayer.magnificationFilter = .linear
            }
        }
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
        imageLayer.magnificationFilter = (zoomLevel ?? 1) >= 2 ? .nearest : .linear
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        if onKeyDown?(event) != true { super.keyDown(with: event) }
    }
}

private extension ImageCanvasView.ZoomState {
    var level: CGFloat? {
        switch self {
        case .fitted: nil
        case .held(let zoom), .free(let zoom, _): zoom
        }
    }
}
