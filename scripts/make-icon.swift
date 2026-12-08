// Renders Pulse's app icon (1024px master) and packs it into AppIcon.icns.
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources"
let S: CGFloat = 1024

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// macOS icon grid: 824pt body centred in 1024 canvas.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: body, xRadius: 186, yRadius: 186)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 40, color: color(0x000000, 0.45).cgColor)
color(0x2A0F5C).setFill()
shape.fill()
ctx.restoreGState()

ctx.saveGState()
shape.addClip()
NSGradient(colors: [color(0x3B1170), color(0x6A1C8E), color(0x1450A6)])!.draw(in: body, angle: -55)
// glows
NSGradient(colors: [color(0xFF6FD8, 0.75), color(0xFF6FD8, 0)])!
    .draw(fromCenter: NSPoint(x: 260, y: 820), radius: 0, toCenter: NSPoint(x: 260, y: 820), radius: 520, options: [])
NSGradient(colors: [color(0x45E3FF, 0.55), color(0x45E3FF, 0)])!
    .draw(fromCenter: NSPoint(x: 860, y: 160), radius: 0, toCenter: NSPoint(x: 860, y: 160), radius: 520, options: [])
// glass highlight
NSGradient(colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)])!
    .draw(in: CGRect(x: 100, y: 560, width: 824, height: 364), angle: -90)
ctx.restoreGState()

// ECG line
let line = NSBezierPath()
let y0: CGFloat = 500
line.move(to: NSPoint(x: 210, y: y0))
line.line(to: NSPoint(x: 380, y: y0))
line.line(to: NSPoint(x: 440, y: y0 + 120))
line.line(to: NSPoint(x: 520, y: y0 - 210))
line.line(to: NSPoint(x: 600, y: y0 + 250))
line.line(to: NSPoint(x: 660, y: y0))
line.line(to: NSPoint(x: 814, y: y0))
line.lineWidth = 46
line.lineCapStyle = .round
line.lineJoinStyle = .round

ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 50, color: color(0xFFB3F0, 0.95).cgColor)
color(0xFFFFFF).setStroke()
line.stroke()
ctx.restoreGState()
color(0xFFFFFF).setStroke()
line.stroke()

// rim
color(0xFFFFFF, 0.25).setStroke()
let rim = NSBezierPath(roundedRect: body.insetBy(dx: 2, dy: 2), xRadius: 184, yRadius: 184)
rim.lineWidth = 3
rim.stroke()

NSGraphicsContext.restoreGraphicsState()

let iconset = URL(fileURLWithPath: outDir).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
let master = rep.representation(using: .png, properties: [:])!
try! master.write(to: URL(fileURLWithPath: outDir).appendingPathComponent("AppIcon-1024.png"))

let master_image = NSImage(data: master)!
for (size, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = size * scale
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                             hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    NSGraphicsContext.current!.imageInterpolation = .high
    master_image.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
    try! r.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
}
print("iconset written")
