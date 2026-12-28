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
    NSColor(red: 0.94, green: 0.94, blue: 0.92, alpha: 1).setFill()
    tile.fill()
    // A papyrus head, which is also a voice: rays of dots bursting from a red stem.
    let small = pixels <= 32
    let ink = NSColor(white: 0.06, alpha: 1), red = NSColor(red: 0.84, green: 0.10, blue: 0.13, alpha: 1)
    func dot(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: (x - size / 2) * s, y: (y - size / 2) * s, width: size * s, height: size * s)).fill()
    }
    let heart = CGPoint(x: 512, y: 424)
    let rays = small ? 5 : 9, rings = small ? 2 : 3
    for ray in 0..<rays {
        let angle = CGFloat.pi * (0.03 + 0.94 * CGFloat(ray) / CGFloat(rays - 1))
        for ring in 0..<rings {
            let reach = small ? 170 + CGFloat(ring) * 135 : 138 + CGFloat(ring) * 96
            dot(heart.x + cos(angle) * reach, heart.y + sin(angle) * reach, small ? 100 : 42 + CGFloat(ring) * 15, ink)
        }
    }
    for step in 0..<(small ? 3 : 4) { dot(heart.x, heart.y - CGFloat(step) * (small ? 112 : 76), small ? 100 : 64, red) }
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: URL(fileURLWithPath: "\(folder)/icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: URL(fileURLWithPath: "\(folder)/icon_\(size)x\(size)@2x.png"))
}
