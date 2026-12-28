import AppKit
import QuartzCore
import SwiftUI

/// A sky of dots: a sun or moon by the time of day, with a sound wave rolling along the bottom.
/// Dots near the pointer light up.
struct DotSky: NSViewRepresentable {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> DotSkyView { DotSkyView() }
    func updateNSView(_ view: DotSkyView, context: Context) { view.moving = active && !reduceMotion }
}

/// Plain layers seen through a sheet of round holes. macOS moves the layers by itself, so this
/// costs the app nothing while it runs.
final class DotSkyView: NSView {
    private static let pitch: CGFloat = 13

    var moving = false { didSet { if moving != oldValue { animate() } } }

    private let sky = CAGradientLayer()
    private let field = CALayer()
    private let holes = CALayer()
    private let haze = CAGradientLayer()
    private let glow = CAGradientLayer()
    private var waves: [(layer: CALayer, period: CGFloat, seconds: Double)] = []
    private var twinkles: [CAShapeLayer] = []
    private var drawn: (size: CGSize, hour: Int)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(sky)
        layer?.addSublayer(field)
        field.mask = holes
        // Fainter on the left, behind the numbers.
        haze.colors = [CGColor(gray: 1, alpha: 0.05), CGColor(gray: 1, alpha: 0.07), CGColor(gray: 1, alpha: 0.2)]
        haze.locations = [0, 0.5, 0.8]
        haze.startPoint = CGPoint(x: 0, y: 0.5)
        haze.endPoint = CGPoint(x: 1, y: 0.5)
        glow.type = .radial
        glow.colors = [CGColor(gray: 1, alpha: 0.9), CGColor(gray: 1, alpha: 0)]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.bounds.size = CGSize(width: 170, height: 170)
        glow.opacity = 0
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let hour = Calendar.current.component(.hour, from: .now)
        guard bounds.width > 0, drawn?.size != bounds.size || drawn?.hour != hour else { return }
        drawn = (bounds.size, hour)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sky.frame = bounds
        sky.colors = Theme.sky(hour: hour).map { NSColor($0).cgColor }
        field.frame = bounds
        haze.frame = bounds
        holes.frame = bounds
        holes.contents = holesImage()
        draw(night: !(6..<19).contains(hour))
        CATransaction.commit()
        animate()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp], owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        glow.position = convert(event.locationInWindow, from: nil)
        glow.opacity = 1
    }

    override func mouseExited(with event: NSEvent) { glow.opacity = 0 }

    private func holesImage() -> CGImage? {
        let scale = window?.backingScaleFactor ?? 2
        guard let context = CGContext(data: nil, width: Int(bounds.width * scale), height: Int(bounds.height * scale), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: scale, y: -scale)
        context.setFillColor(.white)
        for cell in cells() { context.fillEllipse(in: cell.insetBy(dx: 3.2, dy: 3.2)) }
        return context.makeImage()
    }

    private func cells() -> [CGRect] {
        (0..<Int(bounds.height / Self.pitch)).flatMap { row in
            (0..<Int(bounds.width / Self.pitch)).map { column in
                CGRect(x: CGFloat(column) * Self.pitch, y: CGFloat(row) * Self.pitch, width: Self.pitch, height: Self.pitch)
            }
        }
    }

    private func draw(night: Bool) {
        field.sublayers?.forEach { $0.removeFromSuperlayer() }
        waves = []
        twinkles = []
        field.addSublayer(haze)

        for (period, height, level, seconds) in [(312.0, 26.0, 0.80, 15.0), (208.0, 15.0, 0.87, -9.0)] as [(CGFloat, CGFloat, CGFloat, Double)] {
            let wave = CALayer()
            // Four steps, each a little lower and adding a little light, give a soft edge.
            for step in 0..<4 {
                let path = CGMutablePath()
                let y = bounds.height * level + CGFloat(step) * 11
                path.move(to: CGPoint(x: -period, y: bounds.height + 40))
                for x in stride(from: -period, through: bounds.width + period, by: 6) {
                    path.addLine(to: CGPoint(x: x, y: y + height * sin(x / period * 2 * .pi)))
                }
                path.addLine(to: CGPoint(x: bounds.width + period, y: bounds.height + 40))
                let shape = CAShapeLayer()
                shape.path = path
                shape.fillColor = CGColor(gray: 1, alpha: 0.1)
                wave.addSublayer(shape)
            }
            field.addSublayer(wave)
            waves.append((wave, period, seconds))
        }

        let centre = CGPoint(x: bounds.width - 98, y: 84)
        func away(_ r: CGRect, _ p: CGPoint) -> CGFloat { hypot(r.midX - p.x, r.midY - p.y) }
        let all = cells()
        let disc = all.filter { away($0, centre) < 47 && !(night && away($0, CGPoint(x: centre.x + 24, y: centre.y - 14)) < 41) }
        add(disc, light: 1)
        if night {
            let open = all.filter { away($0, centre) > 75 && $0.midY < bounds.height * 0.7 }
            for group in 0..<3 {
                let stars = open.enumerated().filter { ($0.offset * 73 + group * 29) % 97 == 0 }.map(\.element)
                twinkles.append(add(stars, light: 0.85))
            }
        } else {
            for (inner, outer) in [(47.0, 62.0), (62.0, 78.0)] as [(CGFloat, CGFloat)] {
                let ring = all.filter { r in (inner..<outer).contains(away(r, centre)) && Int(r.minX / Self.pitch + r.minY / Self.pitch).isMultiple(of: 2) }
                twinkles.append(add(ring, light: 0.5))
            }
        }
        field.addSublayer(glow)
    }

    @discardableResult
    private func add(_ cells: [CGRect], light: CGFloat) -> CAShapeLayer {
        let path = CGMutablePath()
        path.addRects(cells)
        let layer = CAShapeLayer()
        layer.path = path
        layer.fillColor = CGColor(gray: 1, alpha: light)
        field.addSublayer(layer)
        return layer
    }

    private func animate() {
        for (layer, period, seconds) in waves {
            layer.removeAllAnimations()
            guard moving else { continue }
            let roll = CABasicAnimation(keyPath: "position.x")
            roll.byValue = seconds > 0 ? -period : period
            roll.duration = abs(seconds)
            roll.repeatCount = .infinity
            layer.add(roll, forKey: "roll")
        }
        for (i, layer) in twinkles.enumerated() {
            layer.removeAllAnimations()
            guard moving else { continue }
            let twinkle = CABasicAnimation(keyPath: "opacity")
            twinkle.fromValue = 1
            twinkle.toValue = 0.25
            twinkle.duration = 1.7 + Double(i) * 0.6
            twinkle.autoreverses = true
            twinkle.repeatCount = .infinity
            twinkle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(twinkle, forKey: "twinkle")
        }
    }
}
