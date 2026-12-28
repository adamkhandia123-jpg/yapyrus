import SwiftUI

/// The app's look: a sky that follows the time of day, frosted cards, dot-matrix numbers and one red accent.
enum Theme {
    static let red = Color(red: 0.93, green: 0.16, blue: 0.18)
    static let faint = Color.white.opacity(0.16)
    static let quiet = Color.white.opacity(0.78)

    /// Kept dark enough at every hour for white text to stay readable.
    static func sky(hour: Int) -> [Color] {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
        return switch hour {
        case 5..<8: [c(38, 44, 78), c(104, 74, 92), c(128, 84, 78)]      // dawn
        case 8..<17: [c(26, 58, 104), c(44, 88, 138), c(48, 88, 128)]    // day
        case 17..<20: [c(28, 30, 66), c(82, 54, 92), c(126, 70, 76)]     // dusk
        default: [c(6, 8, 16), c(14, 18, 36), c(28, 34, 58)]             // night
        }
    }
}

struct Sky: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            LinearGradient(colors: Theme.sky(hour: Calendar.current.component(.hour, from: context.date)),
                           startPoint: .top, endPoint: .bottom)
        }
        .overlay {
            Canvas { canvas, size in
                var dots = Path()
                for x in stride(from: 9.0, to: size.width, by: 18) {
                    for y in stride(from: 9.0, to: size.height, by: 18) {
                        dots.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                    }
                }
                canvas.fill(dots, with: .color(.white.opacity(0.07)))
            }
        }
        .ignoresSafeArea()
    }
}

/// Numbers drawn from round dots on a 5 by 7 grid.
struct DotText: View {
    let text: String
    var dot: CGFloat = 4
    var gap: CGFloat = 1.4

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
            canvas.fill(path, with: .color(.white))
        }
        .frame(width: max(0, CGFloat(columns.count) * pitch - gap) + 3, height: 7 * pitch - gap + 3) // room so edge dots aren't cut
        .accessibilityElement()
        .accessibilityLabel(text)
    }
}

/// A frosted card with a small heading, in the style of Weather.
struct Card<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title.uppercased(), systemImage: symbol)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.quiet)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.black.opacity(0.2), in: .rect(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.1)) }
    }
}

struct PillButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(.white.opacity(configuration.isPressed ? 0.28 : 0.14), in: .capsule)
            .contentShape(.capsule)
    }
}
