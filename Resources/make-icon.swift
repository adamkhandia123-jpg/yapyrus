// Draws the app icon: swift Resources/make-icon.swift <output.iconset>
import AppKit

let folder = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels) / 1024
    let tile = NSBezierPath(roundedRect: NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s),
                            xRadius: 186 * s, yRadius: 186 * s)
    NSGradient(starting: NSColor(white: 0.20, alpha: 1), ending: NSColor(white: 0.04, alpha: 1))!.draw(in: tile, angle: -90)
    let bars: [CGFloat] = [120, 250, 420, 300, 480, 220, 130]
    for (i, h) in bars.enumerated() {
        let x = 512 + (CGFloat(i) - 3) * 88 - 24
        (i == 4 ? NSColor.systemRed : NSColor.white).setFill()
        NSBezierPath(roundedRect: NSRect(x: x * s, y: (512 - h / 2) * s, width: 48 * s, height: h * s),
                     xRadius: 24 * s, yRadius: 24 * s).fill()
    }
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: URL(fileURLWithPath: "\(folder)/icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: URL(fileURLWithPath: "\(folder)/icon_\(size)x\(size)@2x.png"))
}
