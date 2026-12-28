import AppKit
import QuartzCore
import SwiftUI

/// Turns raw loudness into bar heights: quick to rise, gentle to fall.
final class LevelTrack {
    /// Asked for the current loudness, 0...1, each time a new bar is due.
    var source: () -> CGFloat = { 0 }
    private var smoothed: CGFloat = 0

    func reset() { smoothed = 0 }

    func next() -> CGFloat {
        let level = min(max(source(), 0), 1)
        smoothed += (level - smoothed) * (level > smoothed ? 0.75 : 0.4)
        return smoothed
    }
}

struct Waveform: NSViewRepresentable {
    let track: LevelTrack
    func makeNSView(context: Context) -> WaveformView { WaveformView(track: track) }
    func updateNSView(_ view: WaveformView, context: Context) {}
}

/// One long slide that macOS runs by itself outside the app. Murmur only sets the height of
/// each new bar, 20 times a second, so a busy moment in the app can't make the motion stutter.
final class WaveformView: NSView {
    private static let interval = 0.05
    private static let step: CGFloat = 8
    private static let barWidth: CGFloat = 4.5
    private static let hours = 6.0

    private let track: LevelTrack
    private let edge = CALayer()
    private let slide = CALayer()
    private let fade = CAGradientLayer()
    private var bars: [CALayer] = []
    private var timer: Timer?
    private var began: CFTimeInterval = 0
    private var nextBar = 0

    init(track: LevelTrack) {
        self.track = track
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(edge)
        edge.addSublayer(slide)
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
        fade.colors = [0, 0.4, 1, 0].map { CGColor(gray: 1, alpha: $0) }
        fade.locations = [0, 0.08, 0.96, 1]
        layer?.mask = fade
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window == nil ? stop() : start()
    }

    override func layout() {
        super.layout()
        withoutAnimation {
            edge.position = CGPoint(x: bounds.width, y: bounds.midY)
            fade.frame = bounds
        }
    }

    private func start() {
        guard timer == nil else { return }
        withoutAnimation {
            bars = (0..<80).map { i in
                let bar = CALayer()
                bar.backgroundColor = .white
                bar.cornerRadius = Self.barWidth / 2
                // Starts as a quiet row of dots across the panel.
                bar.frame = Self.frame(slot: i - 79, height: 3)
                slide.addSublayer(bar)
                return bar
            }
        }
        nextBar = 0
        began = CACurrentMediaTime()
        let distance = Self.step / Self.interval * Self.hours * 3600
        let motion = CABasicAnimation(keyPath: "position.x")
        motion.fromValue = 0
        motion.toValue = -distance
        motion.duration = Self.hours * 3600
        motion.beginTime = slide.convertTime(began, from: nil)
        motion.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        slide.add(motion, forKey: "slide")
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.addDueBars() }
        }
        timer.tolerance = 0.01
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        slide.removeAllAnimations()
        bars.forEach { $0.removeFromSuperlayer() }
        bars = []
    }

    private func addDueBars() {
        let due = Int((CACurrentMediaTime() - began) / Self.interval)
        guard due >= nextBar else { return }
        withoutAnimation {
            for slot in max(nextBar, due - bars.count + 1)...due {
                // One ahead, so each bar is ready before it slides into view.
                bars[slot % bars.count].frame = Self.frame(slot: slot + 1, height: max(3, bounds.height * track.next()))
            }
        }
        nextBar = due + 1
    }

    private static func frame(slot: Int, height: CGFloat) -> CGRect {
        CGRect(x: CGFloat(slot) * step, y: -height / 2, width: barWidth, height: height)
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}
