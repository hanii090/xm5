// Rebuilds the Mac icon from the square XM5 artwork.
import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3,
    let image = NSImage(contentsOf: URL(fileURLWithPath: arguments[1]))
else { fatalError("usage: render-icon.swift <input.png> <output.icns>") }

func png(size: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let inset = CGFloat(size) * 0.09
    let tile = CGRect(x: inset, y: inset, width: CGFloat(size) - 2 * inset, height: CGFloat(size) - 2 * inset)
    NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.23, yRadius: tile.width * 0.23).addClip()
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: tile)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

// The ICNS header and every PNG element store their total size in network byte order.
func element(_ name: String, content: Data) -> Data {
    var length = UInt32(content.count + 8).bigEndian
    var data = Data(name.utf8)
    withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
    data.append(content)
    return data
}

let sizes = [16, 32, 64, 128, 256, 512, 1024]
let images = Dictionary(uniqueKeysWithValues: sizes.map { ($0, png(size: $0)) })
let variants = [
    ("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128), ("ic08", 256), ("ic09", 512), ("ic10", 1024),
    ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512),
]
var family = Data()
for (name, size) in variants {
    family.append(element(name, content: images[size]!))
}
try element("icns", content: family).write(to: URL(fileURLWithPath: arguments[2]), options: .atomic)
