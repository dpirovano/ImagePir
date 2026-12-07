import CoreGraphics

enum CanvasGeometry {
    /// The rect (in view points) where an image is drawn when "fit to screen":
    /// as large as possible inside `bounds`, centered, but never above 100%
    /// (one image pixel per screen pixel). Edges are snapped to whole screen pixels.
    static func fitRect(imagePixelSize: CGSize, in bounds: CGRect, backingScale: CGFloat) -> CGRect {
        guard imagePixelSize.width > 0, imagePixelSize.height > 0,
              bounds.width > 0, bounds.height > 0 else { return .zero }
        let scale = max(backingScale, 1)
        let native = CGSize(width: imagePixelSize.width / scale, height: imagePixelSize.height / scale)
        let factor = min(bounds.width / native.width, bounds.height / native.height, 1)
        let width = native.width * factor
        let height = native.height * factor
        let rect = CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
        return snap(rect, scale: scale)
    }

    /// Size in points of an image shown at `zoom` (1 = 100%, one image pixel per screen pixel).
    static func zoomedSize(imagePixelSize: CGSize, zoom: CGFloat, backingScale: CGFloat) -> CGSize {
        let scale = max(backingScale, 1)
        return CGSize(width: imagePixelSize.width * zoom / scale, height: imagePixelSize.height * zoom / scale)
    }

    /// Where a zoomed image goes while the mouse button is held (FastStone-style panning).
    ///
    /// The cursor's position inside the fitted image picks the image point shown under
    /// the cursor, so pressing keeps the point you clicked under the cursor, and moving
    /// from one edge of the fitted image to the other travels across the whole image.
    /// The image never leaves a black gap at a screen edge, and is centered on any axis
    /// where it is smaller than the screen.
    static func zoomedRect(fitRect: CGRect, zoomedSize: CGSize, cursor: CGPoint,
                           bounds: CGRect, backingScale: CGFloat) -> CGRect {
        func axis(fitMin: CGFloat, fitLength: CGFloat, size: CGFloat,
                  cursor: CGFloat, boundsMin: CGFloat, boundsLength: CGFloat) -> CGFloat {
            if size <= boundsLength { return boundsMin + (boundsLength - size) / 2 }
            let fraction = fitLength > 0 ? min(max((cursor - fitMin) / fitLength, 0), 1) : 0.5
            let origin = cursor - fraction * size
            return min(max(origin, boundsMin + boundsLength - size), boundsMin)
        }
        let x = axis(fitMin: fitRect.minX, fitLength: fitRect.width, size: zoomedSize.width,
                     cursor: cursor.x, boundsMin: bounds.minX, boundsLength: bounds.width)
        let y = axis(fitMin: fitRect.minY, fitLength: fitRect.height, size: zoomedSize.height,
                     cursor: cursor.y, boundsMin: bounds.minY, boundsLength: bounds.height)
        return snap(CGRect(origin: CGPoint(x: x, y: y), size: zoomedSize), scale: max(backingScale, 1))
    }

    /// Keeps a freely zoomed image (pinch) on screen: no black gap at a screen edge, and
    /// centered on any axis where it is smaller than the screen.
    static func clampedOrigin(_ origin: CGPoint, size: CGSize, bounds: CGRect) -> CGPoint {
        func axis(_ origin: CGFloat, size: CGFloat, boundsMin: CGFloat, boundsLength: CGFloat) -> CGFloat {
            if size <= boundsLength { return boundsMin + (boundsLength - size) / 2 }
            return min(max(origin, boundsMin + boundsLength - size), boundsMin)
        }
        return CGPoint(x: axis(origin.x, size: size.width, boundsMin: bounds.minX, boundsLength: bounds.width),
                       y: axis(origin.y, size: size.height, boundsMin: bounds.minY, boundsLength: bounds.height))
    }

    /// Origin of an image resized to `newSize` so that the image point under `anchor` stays there.
    static func anchoredOrigin(oldRect: CGRect, newSize: CGSize, anchor: CGPoint) -> CGPoint {
        let fx = oldRect.width > 0 ? (anchor.x - oldRect.minX) / oldRect.width : 0.5
        let fy = oldRect.height > 0 ? (anchor.y - oldRect.minY) / oldRect.height : 0.5
        return CGPoint(x: anchor.x - fx * newSize.width, y: anchor.y - fy * newSize.height)
    }

    /// Whether the thumbnail strip should appear (true), disappear (false) or stay as it is (nil)
    /// for a mouse at height `mouseY` in a view `viewHeight` tall (origin at the bottom):
    /// it appears at the top edge and goes away once the mouse is well below it.
    static func stripVisibilityChange(mouseY: CGFloat, viewHeight: CGFloat, stripHeight: CGFloat,
                                      isVisible: Bool) -> Bool? {
        edgePanelVisibilityChange(distanceFromEdge: viewHeight - mouseY, panelSize: stripHeight, isVisible: isVisible)
    }

    /// Same rule for any panel that slides in from a screen edge: it appears when the mouse
    /// touches the edge and goes away once the mouse is well past the panel.
    static func edgePanelVisibilityChange(distanceFromEdge: CGFloat, panelSize: CGFloat, isVisible: Bool) -> Bool? {
        if !isVisible, distanceFromEdge <= 6 { return true }
        if isVisible, distanceFromEdge > panelSize + 40 { return false }
        return nil
    }

    static func snap(_ rect: CGRect, scale: CGFloat) -> CGRect {
        func r(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        let minX = r(rect.minX), minY = r(rect.minY)
        return CGRect(x: minX, y: minY, width: r(rect.maxX) - minX, height: r(rect.maxY) - minY)
    }
}
