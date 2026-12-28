import SwiftUI

/// Near-black, a mosaic of tiles, round dots, and one red.
enum Theme {
    static let ink = Color(white: 0.035)
    static let tile = Color(white: 0.095)
    static let paper = Color(red: 0.94, green: 0.94, blue: 0.92)
    static let red = Color(red: 0.84, green: 0.10, blue: 0.13)
    static let quiet = Color.white.opacity(0.66)

    static func sky(hour: Int) -> [Color] {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
        return switch hour {
        case 5..<8: [c(52, 40, 84), c(148, 74, 84), c(196, 104, 72)]
        case 8..<17: [c(16, 58, 128), c(34, 96, 168), c(62, 132, 188)]
        case 17..<20: [c(38, 28, 82), c(132, 48, 92), c(198, 84, 62)]
        default: [c(8, 10, 26), c(16, 22, 54), c(34, 40, 86)]
        }
    }
}

enum TileStyle {
    case dark, paper, red

    var fill: Color { switch self { case .dark: Theme.tile; case .paper: Theme.paper; case .red: Theme.red } }
    var ink: Color { self == .paper ? Color(white: 0.06) : .white }
    var quiet: Color { switch self { case .dark: Theme.quiet; case .paper: Color(white: 0.06).opacity(0.7); case .red: .white.opacity(0.9) } }
}

struct Tile<Content: View>: View {
    let title: String
    var style = TileStyle.dark
    @ViewBuilder let content: Content
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(style.quiet)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .foregroundStyle(style.ink)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(style.fill, in: .rect(cornerRadius: 26, style: .continuous))
        .scaleEffect(hovering && !reduceMotion ? 1.012 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: hovering)
        .onHover { hovering = $0 }
    }
}

struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
    }
}

struct PillButton: ButtonStyle {
    var prominent = false
    /// Solid enough to read over a picture.
    var overPicture = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(prominent ? Color.black : .white)
            .padding(.horizontal, 13).padding(.vertical, 7)
            .background(prominent ? AnyShapeStyle(Theme.paper) : AnyShapeStyle(overPicture ? Color.black.opacity(0.62) : .white.opacity(0.12)), in: .capsule)
            .contentShape(.capsule)
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

/// Tiles rise into place one after another when a page first opens.
struct Entrance: ViewModifier {
    let order: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 22)
            .onAppear {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.78).delay(Double(order) * 0.05)) { shown = true }
            }
    }
}

/// How much room a page has, so it can fill a big window instead of floating in the middle.
struct Room: Equatable {
    var size = CGSize(width: 960, height: 820)
    /// Everything on the home page grows by this much.
    var scale: CGFloat { min(1.8, max(1, min((size.width - 48) / 992, (size.height - 120) / 760))) }
    var isWide: Bool { size.width >= 1240 }
}

extension EnvironmentValues {
    @Entry var room = Room()
}

extension View {
    func entrance(_ order: Int) -> some View { modifier(Entrance(order: order)) }
}

/// Text drawn from round dots on a 5 by 7 grid.
struct DotText: View {
    let text: String
    var dot: CGFloat = 4
    var gap: CGFloat = 1.4
    var color = Color.white

    private static let glyphs: [Character: [String]] = [
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
        "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        "h": ["10000", "10000", "10110", "11001", "10001", "10001", "10001"],
        "e": ["00000", "00000", "01110", "10001", "11111", "10000", "01110"],
        "l": ["110", "010", "010", "010", "010", "010", "111"],
        "o": ["00000", "00000", "01110", "10001", "10001", "10001", "01110"],
        "m": ["00000", "00000", "11010", "10101", "10101", "10101", "10101"],
        ",": ["00", "00", "00", "00", "01", "01", "10"],
        " ": ["00", "00", "00", "00", "00", "00", "00"],
    ]

    private var columns: [[Bool]] {
        var out: [[Bool]] = []
        for character in text {
            guard let rows = Self.glyphs[character] else { continue }
            let grid = rows.map { Array($0) }
            if !out.isEmpty { out.append(Array(repeating: false, count: 7)) }
            for x in grid[0].indices { out.append(grid.map { $0[x] == "1" }) }
        }
        return out
    }

    var body: some View {
        let columns = columns
        let pitch = dot + gap
        Canvas { canvas, _ in
            var path = Path()
            for (x, column) in columns.enumerated() {
                for (y, on) in column.enumerated() where on {
                    path.addEllipse(in: CGRect(x: 1 + CGFloat(x) * pitch, y: 1 + CGFloat(y) * pitch, width: dot, height: dot))
                }
            }
            canvas.fill(path, with: .color(color))
        }
        .frame(width: max(0, CGFloat(columns.count) * pitch - gap) + 3, height: 7 * pitch - gap + 3) // room so edge dots aren't cut
        .accessibilityElement()
        .accessibilityLabel(text)
    }
}

/// A dotted number that counts up to its value.
struct DotNumber: View, Animatable {
    var value: Double
    var dot: CGFloat = 4
    var gap: CGFloat = 1.4
    var color = Color.white
    var format: (Int) -> String = { $0.formatted(.number.locale(Locale(identifier: "en_GB"))) }

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { DotText(text: format(Int(value.rounded())), dot: dot, gap: gap, color: color) }
}
