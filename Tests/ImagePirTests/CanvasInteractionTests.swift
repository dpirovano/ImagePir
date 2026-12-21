import AppKit
import Testing
@testable import ImagePir

/// Drives ImageCanvasView with synthesized mouse and wheel events.
@MainActor @Suite struct CanvasInteractionTests {
    let canvas = ImageCanvasView(frame: CGRect(x: 0, y: 0, width: 1512, height: 982))
    let loaded: LoadedImage

    init() throws {
        let context = try #require(CGContext(
            data: nil, width: 600, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // A screen-sized decode of a 6000×4000 photo.
        loaded = LoadedImage(image: try #require(context.makeImage()), originalPixelSize: CGSize(width: 6000, height: 4000))
        canvas.show(loaded)
    }

    private var scale: CGFloat { canvas.backingScale }
    private var fitRect: CGRect {
        CanvasGeometry.fitRect(imagePixelSize: loaded.originalPixelSize, in: canvas.bounds, backingScale: scale)
    }

    private func mouse(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0,
                           context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func wheel(lines: Int32) -> NSEvent {
        let cg = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0)!
        return NSEvent(cgEvent: cg)!
    }

    @Test func startsFitted() {
        #expect(canvas.imageLayer.frame == fitRect)
        #expect(!canvas.isZoomed)
    }

    @Test func pressZoomsTo100PercentAroundTheClick() {
        let click = CGPoint(x: 400, y: 300)
        canvas.mouseDown(with: mouse(.leftMouseDown, click))
        let frame = canvas.imageLayer.frame
        #expect(canvas.isZoomed)
        #expect(frame.width == 6000 / scale && frame.height == 4000 / scale)
        let before = (click.x - fitRect.minX) / fitRect.width
        let after = (click.x - frame.minX) / frame.width
        #expect(abs(before - after) < 0.001)
    }

    /// SwiftUI views answer hit tests only inside a window, once laid out.
    private func putInWindow() -> NSWindow {
        let window = NSWindow(contentRect: canvas.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = canvas
        canvas.layoutSubtreeIfNeeded()
        return window
    }

    @Test func clicksOnABarDoNotZoomThePhoto() {
        let bar = NonFocusingHostingView(rootView: BottomBarView(model: BottomBarModel()))
        bar.frame = CGRect(x: 0, y: 0, width: canvas.bounds.width, height: BottomBarView.height)
        canvas.addSubview(bar)
        let window = putInWindow()
        defer { window.close() }
        canvas.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 700, y: 20)))
        #expect(!canvas.isZoomed)
        canvas.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 700, y: 300)))
        #expect(canvas.isHeldZoom)
    }

    @Test func ignoresGesturesWhileTheMenuIsOpen() {
        var navigations = 0
        canvas.onNavigate = { _ in navigations += 1 }
        canvas.ignoresGestures = true
        canvas.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 400, y: 300)))
        canvas.scrollWheel(with: wheel(lines: -1))
        #expect(!canvas.isZoomed)
        #expect(navigations == 0)
        canvas.ignoresGestures = false
        canvas.scrollWheel(with: wheel(lines: -1))
        #expect(navigations == 1)
    }

    @Test func dragPansAndReleaseReturnsToFit() {
        canvas.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 756, y: 491)))
        canvas.mouseDragged(with: mouse(.leftMouseDragged, .zero))
        #expect(canvas.imageLayer.frame.origin == .zero)
        canvas.mouseDragged(with: mouse(.leftMouseDragged, CGPoint(x: 1512, y: 982)))
        #expect(canvas.imageLayer.frame.maxX == 1512 && canvas.imageLayer.frame.maxY == 982)
        canvas.mouseUp(with: mouse(.leftMouseUp, CGPoint(x: 1512, y: 982)))
        #expect(!canvas.isZoomed)
        #expect(canvas.imageLayer.frame == fitRect)
    }

    @Test func wheelWhileHeldChangesZoom() {
        canvas.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 756, y: 491)))
        let at100 = canvas.imageLayer.frame.width
        let upEvent = wheel(lines: 3)
        canvas.scrollWheel(with: upEvent)
        let zoomedIn = canvas.imageLayer.frame.width
        #expect(upEvent.isDirectionInvertedFromDevice ? zoomedIn < at100 : zoomedIn > at100)
        for _ in 0..<50 { canvas.scrollWheel(with: wheel(lines: upEvent.isDirectionInvertedFromDevice ? -10 : 10)) }
        #expect(abs(canvas.imageLayer.frame.width - 6000 / scale * ImageCanvasView.maxZoom) < 1)
        for _ in 0..<50 { canvas.scrollWheel(with: wheel(lines: upEvent.isDirectionInvertedFromDevice ? 10 : -10)) }
        #expect(abs(canvas.imageLayer.frame.width - fitRect.width) < 1)
    }

    @Test func wheelAloneNavigates() {
        var moves: [Bool] = []
        canvas.onNavigate = { moves.append($0) }
        let down = wheel(lines: -1)
        canvas.scrollWheel(with: down)
        canvas.scrollWheel(with: wheel(lines: 1))
        #expect(moves == (down.isDirectionInvertedFromDevice ? [false, true] : [true, false]))
        #expect(!canvas.isZoomed)
    }

    @Test func fullResolutionIsUsedWhileZoomed() throws {
        var asked = 0
        canvas.onNeedFullResolution = { asked += 1 }
        canvas.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 756, y: 491)))
        #expect(asked == 1)
        let context = try #require(CGContext(
            data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let full = try #require(context.makeImage())
        canvas.setFullResolution(full, for: loaded)
        #expect((canvas.imageLayer.contents as! CGImage) === full)
        canvas.mouseUp(with: mouse(.leftMouseUp, CGPoint(x: 756, y: 491)))
        canvas.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 756, y: 491)))
        #expect(asked == 1)
        #expect((canvas.imageLayer.contents as! CGImage) === full)
    }

    // MARK: Free zoom (pinch, presets)

    private var center: CGPoint { CGPoint(x: canvas.bounds.midX, y: canvas.bounds.midY) }

    @Test func pinchKeepsThePointUnderTheFingers() {
        let point = CGPoint(x: 500, y: 350)
        let before = canvas.imageLayer.frame
        let fraction = ((point.x - before.minX) / before.width, (point.y - before.minY) / before.height)
        canvas.zoom(by: 3, around: point)
        let after = canvas.imageLayer.frame
        #expect(canvas.isZoomed && !canvas.isHeldZoom)
        #expect(abs(after.width - before.width * 3) < 1)
        #expect(abs((point.x - after.minX) / after.width - fraction.0) < 0.002)
        #expect(abs((point.y - after.minY) / after.height - fraction.1) < 0.002)
    }

    @Test func pinchingBelowFitReturnsToFit() {
        canvas.zoom(by: 0.5, around: center)
        #expect(!canvas.isZoomed)
        canvas.zoom(by: 2, around: center)
        #expect(canvas.isZoomed)
        canvas.zoom(by: 0.4, around: center)
        #expect(!canvas.isZoomed)
        #expect(canvas.imageLayer.frame == fitRect)
    }

    @Test func panStaysWithinTheImage() {
        canvas.setZoom(1)
        canvas.pan(by: CGVector(dx: 100_000, dy: 100_000))
        #expect(canvas.imageLayer.frame.minX == 0 && canvas.imageLayer.frame.minY == 0)
        canvas.pan(by: CGVector(dx: -100_000, dy: -100_000))
        #expect(canvas.imageLayer.frame.maxX == canvas.bounds.maxX && canvas.imageLayer.frame.maxY == canvas.bounds.maxY)
    }

    @Test func presetsZoomToFixedLevelsAroundTheCenter() {
        var reported: [CGFloat?] = []
        canvas.onZoomChanged = { reported.append($0) }
        canvas.setZoom(1)
        #expect(canvas.imageLayer.frame.width == 6000 / scale)
        #expect(abs(canvas.imageLayer.frame.midX - center.x) < 1)
        canvas.setZoom(2)
        #expect(canvas.imageLayer.frame.width == 12000 / scale)
        canvas.setZoom(nil)
        #expect(!canvas.isZoomed)
        #expect(reported == [1, 2, nil])
    }

    @Test func newPhotoIsFitted() {
        canvas.setZoom(2)
        canvas.show(loaded)
        #expect(!canvas.isZoomed)
        #expect(canvas.imageLayer.frame == fitRect)
    }

    @Test func clickWhileFreelyZoomedBehavesAsUsual() {
        canvas.setZoom(2)
        canvas.mouseDown(with: mouse(.leftMouseDown, center))
        #expect(canvas.isHeldZoom)
        #expect(canvas.imageLayer.frame.width == 6000 / scale)
        canvas.mouseUp(with: mouse(.leftMouseUp, center))
        #expect(!canvas.isZoomed)
    }

    @Test func trackpadScrollPansInsteadOfNavigatingWhenZoomed() {
        var moves = 0
        canvas.onNavigate = { _ in moves += 1 }
        canvas.setZoom(1)
        let before = canvas.imageLayer.frame
        let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 80, wheel2: 0, wheel3: 0)!
        cg.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        let event = NSEvent(cgEvent: cg)!
        #expect(event.hasPreciseScrollingDeltas)
        canvas.scrollWheel(with: event)
        #expect(moves == 0)
        #expect(canvas.imageLayer.frame != before)
        #expect(canvas.isZoomed)
    }

    @Test func clampedOriginCentersSmallAxesAndAvoidsGaps() {
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let wide = CGSize(width: 3000, height: 600)
        #expect(CanvasGeometry.clampedOrigin(CGPoint(x: 50, y: -400), size: wide, bounds: bounds) == CGPoint(x: 0, y: 100))
        #expect(CanvasGeometry.clampedOrigin(CGPoint(x: -5000, y: 0), size: wide, bounds: bounds).x == -2000)
        let anchored = CanvasGeometry.anchoredOrigin(
            oldRect: CGRect(x: 0, y: 0, width: 100, height: 100), newSize: CGSize(width: 200, height: 200),
            anchor: CGPoint(x: 25, y: 75))
        #expect(anchored == CGPoint(x: -25, y: -75))
    }
}
