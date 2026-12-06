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
}
