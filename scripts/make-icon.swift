// Writes Resources/AppIcon.icns. With an image argument, that square artwork is
// clipped into the macOS icon shape with a shadow; without one, a built-in drawing is used.
// Run from the project root:
//   swift scripts/make-icon.swift [path/to/artwork.png] [--out path.icns]
import AppKit

let canvas: CGFloat = 1024
// Apple's macOS icon grid: the shape is 824 pt inside a 1024 pt canvas.
let shapeInset: CGFloat = 100
let cornerRadius: CGFloat = 185

let arguments = Array(CommandLine.arguments.dropFirst())
let outIndex = arguments.firstIndex(of: "--out")
let outPath = outIndex.map { arguments[$0 + 1] } ?? "Resources/AppIcon.icns"
let artworkPath = arguments.first { !$0.hasPrefix("--") && $0 != outPath }
let artwork: CGImage? = artworkPath.map { path in
    guard let image = NSImage(contentsOfFile: path),
          let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        fatalError("Cannot read image at \(path)")
    }
    return cg
}

let shape = CGRect(x: shapeInset, y: shapeInset, width: canvas - 2 * shapeInset, height: canvas - 2 * shapeInset)
let squircle = CGPath(roundedRect: shape, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

func drawArtwork(_ image: CGImage, in ctx: CGContext) {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    ctx.interpolationQuality = .high
    ctx.draw(image, in: shape)
    ctx.restoreGState()
}

func drawIcon(in ctx: CGContext) {
    if let artwork {
        drawArtwork(artwork, in: ctx)
        return
    }

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(NSColor(red: 0.13, green: 0.40, blue: 0.30, alpha: 1).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [NSColor(red: 0.20, green: 0.55, blue: 0.40, alpha: 1).cgColor,
                 NSColor(red: 0.09, green: 0.32, blue: 0.24, alpha: 1).cgColor] as CFArray,
        locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: shape.maxY), end: CGPoint(x: 0, y: shape.minY), options: [])
    ctx.restoreGState()

    // Phone body.
    let phone = CGRect(x: 352, y: 232, width: 320, height: 560)
    ctx.addPath(CGPath(roundedRect: phone, cornerWidth: 56, cornerHeight: 56, transform: nil))
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fillPath()
    let screen = phone.insetBy(dx: 28, dy: 52)
    ctx.addPath(CGPath(roundedRect: screen, cornerWidth: 20, cornerHeight: 20, transform: nil))
    ctx.setFillColor(NSColor(red: 0.12, green: 0.38, blue: 0.28, alpha: 1).cgColor)
    ctx.fillPath()

    // Two arrows on the screen: one up (to the device), one down (to the Mac).
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(30)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let up = CGMutablePath()
    up.move(to: CGPoint(x: 460, y: 360)); up.addLine(to: CGPoint(x: 460, y: 640))
    up.move(to: CGPoint(x: 405, y: 585)); up.addLine(to: CGPoint(x: 460, y: 640)); up.addLine(to: CGPoint(x: 515, y: 585))
    let down = CGMutablePath()
    down.move(to: CGPoint(x: 564, y: 640)); down.addLine(to: CGPoint(x: 564, y: 360))
    down.move(to: CGPoint(x: 509, y: 415)); down.addLine(to: CGPoint(x: 564, y: 360)); down.addLine(to: CGPoint(x: 619, y: 415))
    ctx.addPath(up); ctx.addPath(down)
    ctx.strokePath()
}

func png(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    ctx.scaleBy(x: CGFloat(size) / canvas, y: CGFloat(size) / canvas)
    drawIcon(in: ctx)
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try png(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent(outPath).path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote \(outPath)")
