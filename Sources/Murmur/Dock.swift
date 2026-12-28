import AppKit
import SwiftUI

/// The floating tab bar. `position` runs smoothly from 0 to the last page, so dragging the glass
/// moves the pages along with it.
struct Dock: View {
    @Binding var position: Double
    let select: (Page) -> Void
    @State private var dragStart: Double?
    @State private var lastTick = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let width: CGFloat = 96
    private static let height: CGFloat = 46
    private static let last = Double(Page.allCases.count - 1)

    var body: some View {
        ZStack(alignment: .leading) {
            thumb
                .frame(width: Self.width, height: Self.height)
                .scaleEffect(x: dragStart == nil ? 1 : 1.06, y: dragStart == nil ? 1 : 1.1)
                .offset(x: position * Self.width)
            HStack(spacing: 0) {
                ForEach(Array(Page.allCases.enumerated()), id: \.element) { index, page in
                    let near = max(0, 1 - abs(position - Double(index)))
                    Button { go(to: index) } label: {
                        VStack(spacing: 3) {
                            Image(systemName: page.symbol).font(.system(size: 15, weight: .medium)).frame(height: 18)
                            Text(page.rawValue).font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(.white.opacity(0.62 + 0.38 * near))
                        .scaleEffect(reduceMotion ? 1 : 1 + 0.07 * near)
                        .frame(width: Self.width, height: Self.height)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                    .accessibilityAddTraits(near > 0.5 ? .isSelected : [])
                }
            }
        }
        .padding(5)
        .background(Color(white: 0.13).opacity(0.94), in: .capsule)
        .overlay { Capsule().strokeBorder(.white.opacity(0.12)) }
        .shadow(color: .black.opacity(0.5), radius: 22, y: 10)
        .contentShape(.capsule)
        .highPriorityGesture(drag)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: dragStart == nil)
    }

    @ViewBuilder private var thumb: some View {
        if #available(macOS 26, *) {
            Color.clear.glassEffect(.regular.tint(.white.opacity(0.22)).interactive(), in: .capsule)
        } else {
            Capsule().fill(.white.opacity(0.24))
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if dragStart == nil {
                    dragStart = position
                    lastTick = Int(position.rounded())
                }
                let wanted = (dragStart ?? 0) + value.translation.width / Self.width
                position = Self.stretch(wanted)
                let tick = Int(min(max(wanted, 0), Self.last).rounded())
                if tick != lastTick {
                    lastTick = tick
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
            }
            .onEnded { value in
                let landing = (dragStart ?? 0) + value.predictedEndTranslation.width / Self.width
                dragStart = nil
                // A flick moves on by one page at most from where the glass is.
                go(to: Int(min(max(landing, position - 1), position + 1).rounded()))
            }
    }

    /// Past either end it follows less and less, like a rubber band.
    static func stretch(_ wanted: Double) -> Double {
        if wanted < 0 { return -0.28 * (1 - 1 / (1 - wanted)) }
        if wanted > last { return last + 0.28 * (1 - 1 / (1 + wanted - last)) }
        return wanted
    }

    private func go(to index: Int) {
        select(Page.allCases[min(max(index, 0), Page.allCases.count - 1)])
    }
}
