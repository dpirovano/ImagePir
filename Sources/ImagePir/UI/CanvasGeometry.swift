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

    static func snap(_ rect: CGRect, scale: CGFloat) -> CGRect {
        func r(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        let minX = r(rect.minX), minY = r(rect.minY)
        return CGRect(x: minX, y: minY, width: r(rect.maxX) - minX, height: r(rect.maxY) - minY)
    }
}
