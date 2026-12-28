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
    NSGradient(starting: NSColor(red: 0.10, green: 0.16, blue: 0.34, alpha: 1),
               ending: NSColor(red: 0.24, green: 0.42, blue: 0.64, alpha: 1))!.draw(in: tile, angle: -90)
    // A waveform made of dots. Small sizes use fewer, bigger dots so they stay clear.
    let small = pixels <= 32
    let heights = small ? [1, 3, 5, 3, 1] : [1, 3, 5, 7, 5, 3, 1]
    let pitch: CGFloat = small ? 136 : 96, dot: CGFloat = small ? 112 : 72
    for (x, height) in heights.enumerated() {
        (x == heights.count / 2 ? NSColor(red: 0.95, green: 0.20, blue: 0.22, alpha: 1) : .white).setFill()
        for y in 0..<height {
            let cx = 512 + (CGFloat(x) - CGFloat(heights.count - 1) / 2) * pitch
            let cy = 512 + (CGFloat(y) - CGFloat(height - 1) / 2) * pitch
            NSBezierPath(ovalIn: NSRect(x: (cx - dot / 2) * s, y: (cy - dot / 2) * s, width: dot * s, height: dot * s)).fill()
        }
    }
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: URL(fileURLWithPath: "\(folder)/icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: URL(fileURLWithPath: "\(folder)/icon_\(size)x\(size)@2x.png"))
}
