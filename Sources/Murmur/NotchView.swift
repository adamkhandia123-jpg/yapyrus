import SwiftUI

/// Flat top that flares into the screen edge, rounded bottom: the notch, stretched.
struct NotchShape: Shape {
    var floating = false
    var flare: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(flare, radius) }
        set { flare = newValue.first; radius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        if floating { return Path(roundedRect: r, cornerRadius: min(radius, r.height / 2), style: .continuous) }
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + flare, y: r.minY + flare),
                       control: CGPoint(x: r.minX + flare, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + flare, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + flare + radius, y: r.maxY),
                       control: CGPoint(x: r.minX + flare, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - flare - radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - flare, y: r.maxY - radius),
                       control: CGPoint(x: r.maxX - flare, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - flare, y: r.minY + flare))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY),
                       control: CGPoint(x: r.maxX - flare, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct NotchView: View {
    let model: PanelModel
    let notch: NotchGeometry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wing: CGFloat { notch.floating ? 58 : 66 }
    private var open: Bool { model.phase != .hidden }
    private var message: String? {
        if case .message(let text) = model.phase { text } else { nil }
    }
    private var tall: Bool { model.phase == .listening }
    private var flare: CGFloat { open && !notch.floating ? 8 : 0 }
    private var live: Bool { tall && model.liveLines > 0 }
    private var width: CGFloat {
        live ? max(PanelModel.liveWidth + 52, notch.width + wing * 2) : notch.width + (open || notch.floating ? wing * 2 : 0)
    }
    private var liveHeight: CGFloat { CGFloat(model.liveLines) * PanelModel.liveLineHeight }
    private var height: CGFloat {
        notch.height + (live ? 56 + liveHeight : tall ? 70 : message != nil ? 34 : 0)
    }

    private var shape: NotchShape { NotchShape(floating: notch.floating, flare: flare, radius: tall ? 24 : notch.floating ? 19 : 10) }

    var body: some View {
        VStack(spacing: 0) {
            strip.frame(height: notch.height)
            if tall {
                VStack(spacing: 8) {
                    Waveform(track: model.track).frame(height: 30)
                    if live {
                        LiveWords(model: model)
                            .transition(.opacity.animation(.easeOut(duration: 0.2).delay(0.12)))
                    } else {
                        hints.transition(.asymmetric(insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.08))))
                    }
                }
                .padding(.top, 6)
                .padding(.horizontal, 26)
                .transition(.opacity)
            }
            if let message {
                Text(message).font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                    .lineLimit(1).padding(.top, 7).transition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .opacity(open ? 1 : 0)
        .frame(width: width, height: height, alignment: .top)
        .clipShape(shape)
        // The shadow belongs to the plain shape, so moving bars never cause it to be redrawn.
        .background { shape.fill(.black).shadow(color: .black.opacity(tall ? 0.35 : 0), radius: 14, y: 6) }
        .overlay {
            // Keeps the edge visible over dark apps; fades out at the top so the real notch blends in.
            shape.stroke(.white.opacity(open ? 0.16 : 0), lineWidth: 1)
                .mask(LinearGradient(colors: [notch.floating ? .black : .clear, .black], startPoint: .top, endPoint: .center))
        }
        .scaleEffect(notch.floating && !open ? 0.85 : 1, anchor: .top)
        .opacity(notch.floating && !open ? 0 : 1)
        .padding(.top, notch.gap)
        .offset(y: notch.floating && !open && !reduceMotion ? -(notch.gap + notch.height) : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.15)
                                : .spring(response: 0.38, dampingFraction: 0.78),
                   value: model.phase)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.38, dampingFraction: 0.86),
                   value: model.liveLines)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenStatus)
    }

    private var strip: some View {
        HStack(spacing: 0) {
            AppIcon(model: model)
            .frame(width: wing)
            Spacer(minLength: 0)
            status.frame(width: wing)
        }
    }

    @ViewBuilder private var status: some View {
        switch model.phase {
        case .hidden:
            EmptyView()
        case .listening:
            Clock(model: model)
        case .transcribing:
            ProgressDots(animated: !reduceMotion)
        case .sent:
            Image(systemName: "paperplane.fill").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.green)
        case .pasted:
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                .foregroundStyle(.green)
        case .message:
            Image(systemName: "exclamationmark.circle.fill").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.yellow)
        }
    }

    private var hints: some View {
        HStack(spacing: 18) {
            hint(symbol: "return", text: model.isNote ? "Save note" : "Send")
            if !model.isNote { hint(symbol: "option", text: "Paste only") }
        }
    }

    private func hint(symbol: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
            Text(text).font(.system(size: 11, weight: .medium))
        }
        .foregroundStyle(.white.opacity(0.65))
    }

    private var spokenStatus: String {
        switch model.phase {
        case .hidden: ""
        case .listening: model.isNote ? "Listening for a note" : "Listening for \(model.appName)"
        case .transcribing: "Writing your words"
        case .sent: "Sent to \(model.appName)"
        case .pasted: model.isCommand ? "Done" : model.isNote ? "Note saved" : "Pasted into \(model.appName)"
        case .message(let text): text
        }
    }
}

// Each of these redraws alone, so a clock tick or a new word never redraws the whole panel.

private struct AppIcon: View {
    let model: PanelModel
    var body: some View {
        if model.isNote || model.isCommand {
            Image(systemName: model.isNote ? "note.text" : "sparkles").font(.system(size: 16, weight: .medium)).foregroundStyle(.white)
                .frame(width: 22, height: 22)
        } else if let icon = model.appIcon { Image(nsImage: icon) } else { Color.clear.frame(width: 22, height: 22) }
    }
}

private struct Clock: View {
    let model: PanelModel
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(.red).frame(width: 6, height: 6)
            Text(String(format: "%d:%02d", model.elapsed / 60, model.elapsed % 60))
                .font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(.white)
        }
    }
}

/// The latest lines, with older ones fading out at the top.
private struct LiveWords: View {
    let model: PanelModel
    var body: some View {
        Text(model.liveText)
            .font(Font(PanelModel.liveFont)).foregroundStyle(.white)
            .frame(width: PanelModel.liveWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: CGFloat(model.liveLines) * PanelModel.liveLineHeight, alignment: .bottom)
            .clipped()
            .mask {
                LinearGradient(colors: [.white.opacity(model.liveLines == PanelModel.maxLiveLines ? 0.35 : 1), .white],
                               startPoint: .top, endPoint: .center)
            }
    }
}

struct ProgressDots: View {
    let animated: Bool

    var body: some View {
        TimelineView(.animation(paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(.white).frame(width: 5, height: 5)
                        .opacity(animated ? 0.35 + 0.65 * abs(sin(t * 4 - Double(i) * 0.6)) : 0.8)
                }
            }
        }
    }
}
