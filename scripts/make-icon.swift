// Draws ImagePir's app icon and writes Resources/AppIcon.icns.
// Usage: swift scripts/make-icon.swift   (from the project folder; needs iconutil)
import AppKit
import CoreGraphics

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

/// The icon at `size` pixels: a dark rounded square holding a photo frame with
/// mountains and a sun, and a thin "filmstrip" of thumbnails along the top.
func drawIcon(size: Int) -> CGImage {
    let s = CGFloat(size)
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.displayP3)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x * s, y: y * s, width: w * s, height: h * s)
    }
    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: CGColorSpace(name: CGColorSpace.displayP3)!, components: [r, g, b, a])!
    }

    // Background: macOS icon grid (824/1024 body, rounded), near-black gradient.
    let body = rect(100 / 1024, 100 / 1024, 824 / 1024, 824 / 1024)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185 / 1024 * s, cornerHeight: 185 / 1024 * s, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 / 1024 * s), blur: 24 / 1024 * s, color: color(0, 0, 0, 0.45))
    context.addPath(bodyPath)
    context.setFillColor(color(0.05, 0.05, 0.06))
    context.fillPath()
    context.restoreGState()
    context.saveGState()
    context.addPath(bodyPath)
    context.clip()
    let background = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.displayP3)!,
                                colors: [color(0.16, 0.16, 0.18), color(0.03, 0.03, 0.04)] as CFArray,
                                locations: [0, 1])!
    context.drawLinearGradient(background, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])

    // Filmstrip of thumbnails along the top.
    let thumbColors = [color(0.35, 0.55, 0.85), color(0.95, 0.62, 0.35), color(0.55, 0.78, 0.55), color(0.85, 0.45, 0.55)]
    for (index, fill) in thumbColors.enumerated() {
        let thumb = rect((178 + CGFloat(index) * 172) / 1024, 742 / 1024, 152 / 1024, 100 / 1024)
        context.addPath(CGPath(roundedRect: thumb, cornerWidth: 16 / 1024 * s, cornerHeight: 16 / 1024 * s, transform: nil))
        context.setFillColor(index == 1 ? fill : fill.copy(alpha: 0.55)!)
        context.fillPath()
    }
    let selected = rect(348 / 1024, 740 / 1024, 156 / 1024, 104 / 1024).insetBy(dx: -6 / 1024 * s, dy: -6 / 1024 * s)
    context.addPath(CGPath(roundedRect: selected, cornerWidth: 20 / 1024 * s, cornerHeight: 20 / 1024 * s, transform: nil))
    context.setStrokeColor(color(1, 1, 1, 0.9))
    context.setLineWidth(max(1, 7 / 1024 * s))
    context.strokePath()

    // Main photo: sky gradient, sun, two mountains.
    let photo = rect(178 / 1024, 188 / 1024, 668 / 1024, 500 / 1024)
    let photoPath = CGPath(roundedRect: photo, cornerWidth: 34 / 1024 * s, cornerHeight: 34 / 1024 * s, transform: nil)
    context.saveGState()
    context.addPath(photoPath)
    context.clip()
    let sky = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.displayP3)!,
                         colors: [color(0.99, 0.60, 0.33), color(0.93, 0.36, 0.42), color(0.45, 0.25, 0.55)] as CFArray,
                         locations: [0, 0.55, 1])!
    context.drawLinearGradient(sky, start: CGPoint(x: 0, y: photo.maxY), end: CGPoint(x: 0, y: photo.minY), options: [])
    context.setFillColor(color(1, 0.93, 0.70))
    context.fillEllipse(in: rect(590 / 1024, 500 / 1024, 120 / 1024, 120 / 1024))
    func mountain(_ points: [(CGFloat, CGFloat)], _ fill: CGColor) {
        context.beginPath()
        context.move(to: CGPoint(x: points[0].0 / 1024 * s, y: points[0].1 / 1024 * s))
        for point in points.dropFirst() { context.addLine(to: CGPoint(x: point.0 / 1024 * s, y: point.1 / 1024 * s)) }
        context.closePath()
        context.setFillColor(fill)
        context.fillPath()
    }
    mountain([(150, 188), (420, 520), (560, 360), (700, 470), (880, 188)], color(0.18, 0.13, 0.25))
    mountain([(150, 188), (300, 330), (430, 250), (620, 400), (880, 188)], color(0.07, 0.06, 0.10))
    context.restoreGState()
    context.addPath(photoPath)
    context.setStrokeColor(color(1, 1, 1, 0.18))
    context.setLineWidth(max(1, 4 / 1024 * s))
    context.strokePath()

    // Thin side panel hint on the right.
    context.setFillColor(color(1, 1, 1, 0.10))
    context.fill(rect(868 / 1024, 188 / 1024, 6 / 1024, 500 / 1024))
    context.restoreGState()
    return context.makeImage()!
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = base * scale
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let rep = NSBitmapImageRep(cgImage: drawIcon(size: pixels))
        try rep.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
    }
}

let output = root.appendingPathComponent("Resources/AppIcon.icns")
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote \(output.path)")
