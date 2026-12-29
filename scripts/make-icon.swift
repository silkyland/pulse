// Renders Pulse's app icon from Resources/logo/*.svg into AppIcon-1024.png and AppIcon.iconset.
// 32 px and below use pulse-icon-small.svg, whose heavier line survives at that size.
import AppKit

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources")

func load(_ name: String) -> NSImage {
    let url = outDir.appendingPathComponent("logo/\(name).svg")
    guard let image = NSImage(contentsOf: url) else { fatalError("Cannot read \(url.path)") }
    return image
}

func png(_ image: NSImage, _ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let regular = load("pulse-icon"), small = load("pulse-icon-small")
let iconset = outDir.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
try! png(regular, 1024).write(to: outDir.appendingPathComponent("AppIcon-1024.png"))

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = size * scale
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try! png(px <= 32 ? small : regular, px).write(to: iconset.appendingPathComponent(name))
    }
}
print("iconset written")
