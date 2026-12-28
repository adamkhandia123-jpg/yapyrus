import AppKit
import QuartzCore
import SwiftUI

/// Picks the drawing for the chosen style.
struct PanelView: View {
    let model: PanelModel
    let notch: NotchGeometry

    var body: some View {
        switch notch.style {
        case .orb: OrbView(model: model)
        case .edge: EdgeView(model: model)
        default: NotchView(model: model, notch: notch)
        }
    }
}

/// A round button of bars in the bottom corner.
private struct OrbView: View {
    let model: PanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let open = model.phase != .hidden
        HStack(spacing: 10) {
            if let words = model.notice {
                Text(words).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.head)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(.black, in: .capsule)
                    .transition(.opacity.combined(with: .offset(x: 16)))
            }
            ZStack {
                Circle().fill(.black)
                Circle().strokeBorder(.white.opacity(0.18))
                if model.phase == .listening || model.phase == .answering {
                    LevelLayers(track: model.track, look: .bars).frame(width: 40, height: 34)
                } else {
                    PhaseSymbol(phase: model.phase, animated: !reduceMotion)
                }
            }
            .frame(width: 68, height: 68)
            .scaleEffect(open ? 1 : 0.2)
        }
        .shadow(color: .black.opacity(0.35), radius: 12, y: 5)
        .foregroundStyle(.white)
        .opacity(open ? 1 : 0)
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.62), value: model.phase)
        .animation(.smooth(duration: 0.2), value: model.notice)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.spokenStatus)
    }
}

/// The whole screen's border lights up as you speak.
private struct EdgeView: View {
    let model: PanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            if model.phase == .listening || model.phase == .answering { LevelLayers(track: model.track, look: .border).transition(.opacity) }
            if let words = model.notice {
                Text(words).font(.system(size: 14, weight: .medium)).foregroundStyle(.white).lineLimit(1).truncationMode(.head)
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .background(.black, in: .capsule)
                    .frame(maxWidth: 560)
                    .padding(.bottom, 34)
                    .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : 20)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(.smooth(duration: 0.3), value: model.phase)
        .animation(.smooth(duration: 0.2), value: model.notice)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.spokenStatus)
    }
}

struct PhaseSymbol: View {
    let phase: PanelPhase
    let animated: Bool

    var body: some View {
        switch phase {
        case .hidden, .listening: EmptyView()
        case .transcribing: ProgressDots(animated: animated)
        case .answering: Image(systemName: "speaker.wave.2.fill").font(.system(size: 13, weight: .semibold))
        case .sent: Image(systemName: "paperplane.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.green)
        case .pasted: Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.green)
        case .message: Image(systemName: "exclamationmark.circle.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.yellow)
        }
    }
}

/// Layers that follow the loudness. The app sets a target 20 times a second and macOS fills in the movement.
struct LevelLayers: NSViewRepresentable {
    enum Look { case bars, border }
    let track: LevelTrack
    let look: Look

    func makeNSView(context: Context) -> LevelLayersView { LevelLayersView(track: track, look: look) }
    func updateNSView(_ view: LevelLayersView, context: Context) {}
}

final class LevelLayersView: NSView {
    private let track: LevelTrack
    private let look: LevelLayers.Look
    private var shapes: [CALayer] = []
    private var recent = [CGFloat](repeating: 0, count: 5)
    private var timer: Timer?

    init(track: LevelTrack, look: LevelLayers.Look) {
        self.track = track
        self.look = look
        super.init(frame: .zero)
        wantsLayer = true
        shapes = (0..<(look == .bars ? 5 : 8)).map { i in
            let shape = look == .bars ? CALayer() : CAShapeLayer()
            if let border = shape as? CAShapeLayer {
                border.fillColor = nil
                border.strokeColor = CGColor(red: 0.90, green: 0.14, blue: 0.17, alpha: i == 0 ? 0.95 : 0.11)
                border.lineWidth = i == 0 ? 5 : CGFloat(i) * 10 + 4
            } else {
                shape.backgroundColor = i == 2 ? CGColor(red: 0.90, green: 0.14, blue: 0.17, alpha: 1) : .white
                shape.cornerRadius = 2.5
            }
            layer?.addSublayer(shape)
            return shape
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        timer?.invalidate()
        timer = nil
        guard window != nil else { return }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.step() } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    override func layout() {
        super.layout()
        for case let border as CAShapeLayer in shapes {
            border.frame = bounds
            border.path = CGPath(roundedRect: bounds, cornerWidth: 12, cornerHeight: 12, transform: nil)
        }
        step()
    }

    private func step() {
        let level = track.next()
        recent = [level] + recent.dropLast()
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.12)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
        for (i, shape) in shapes.enumerated() {
            if look == .bars {
                let height = max(5, bounds.height * recent[abs(i - 2)])
                shape.bounds = CGRect(x: 0, y: 0, width: 5, height: height)
                shape.position = CGPoint(x: bounds.midX + CGFloat(i - 2) * 9, y: bounds.midY)
            } else {
                shape.opacity = Float(i == 0 ? 0.55 + 0.45 * level : min(1, level * 1.25))
            }
        }
        CATransaction.commit()
    }
}
