import SwiftUI
import UniformTypeIdentifiers

private struct PageTitle: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 40, weight: .light))
            Text(detail).font(.system(size: 14)).foregroundStyle(Theme.quiet).frame(maxWidth: 520, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 10)
        .entrance(0)
    }
}

struct WordsPage: View {
    let words: Words
    @State private var say = ""
    @State private var type = ""

    var body: some View {
        VStack(spacing: 14) {
            PageTitle(title: "Words", detail: "Teach Murmur names it gets wrong, or say a short phrase to type something longer.")
            Tile(title: "Add") {
                HStack(alignment: .bottom, spacing: 12) {
                    field("When I say", "my address", $say)
                    Image(systemName: "arrow.right").foregroundStyle(Theme.quiet).padding(.bottom, 9)
                    field("Type", "12 Example Street, London", $type)
                    Button("Add", action: add).buttonStyle(PillButton(prominent: true)).padding(.bottom, 3)
                        .disabled(say.isEmpty || type.isEmpty)
                }
            }
            Tile(title: "Your words") {
                if words.entries.isEmpty { Caption("Nothing added yet.") }
                VStack(spacing: 0) {
                    ForEach(words.entries) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(entry.say).fontWeight(.medium).frame(width: 220, alignment: .leading)
                            Image(systemName: "arrow.right").font(.system(size: 11)).foregroundStyle(Theme.quiet)
                            Text(entry.type).lineLimit(3)
                            Spacer()
                            Button("Remove") { words.remove(entry) }.buttonStyle(PillButton())
                        }
                        .font(.system(size: 14))
                        .padding(.vertical, 8)
                        .transition(.opacity)
                    }
                }
            }
        }
        .animation(.smooth(duration: 0.25), value: words.entries)
    }

    private func field(_ label: String, _ example: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Caption(label)
            TextField("", text: text, prompt: Text(example).foregroundStyle(.white.opacity(0.5)))
                .textFieldStyle(.plain).font(.system(size: 14))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.white.opacity(0.07), in: .rect(cornerRadius: 12))
                .accessibilityLabel(label)
                .onSubmit(add)
        }
    }

    private func add() {
        guard !say.isEmpty, !type.isEmpty else { return }
        words.add(say: say, type: type)
        say = ""
        type = ""
    }
}

struct FilesPage: View {
    let files: FileTranscriber
    let notes: Notes
    @State private var choosing = false
    @State private var hovering = false
    @State private var copied = false
    @State private var saved = false

    var body: some View {
        VStack(spacing: 14) {
            PageTitle(title: "Files", detail: "Turn a recording or video into text. Murmur can only read the file you pick, and nothing leaves your Mac.")
            switch files.state {
            case .idle: drop(message: nil)
            case .failed(let problem): drop(message: problem)
            case .working(let name, let fraction):
                Tile(title: "Listening") {
                    Text(name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                    DotProgress(fraction: fraction)
                    HStack {
                        Caption("Long recordings can take a minute or two.")
                        Spacer()
                        Button("Cancel") { files.reset() }.buttonStyle(PillButton())
                    }
                }
            case .done(let name, let text):
                Tile(title: name) {
                    Text(text).font(.system(size: 14)).lineSpacing(3).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        Button(copied ? "Copied" : "Copy") { Paster.copy(text); copied = true }
                        Button(saved ? "Saved" : "Save as note") { notes.add(text); saved = true }.disabled(saved)
                        Spacer()
                        Button("Another file") { files.reset() }
                    }
                    .buttonStyle(PillButton())
                }
            }
        }
        .animation(.smooth(duration: 0.25), value: files.state)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.audio, .movie]) { result in
            if case .success(let url) = result { start(url) }
        }
    }

    private func start(_ url: URL) {
        copied = false
        saved = false
        files.start(url)
    }

    private func drop(message: String?) -> some View {
        VStack(spacing: 18) {
            DotWave(lively: hovering).frame(width: 300, height: 84)
            Text(hovering ? "Let go to start" : "Drop a file here").font(.system(size: 22, weight: .light))
            if let message { Text(message).font(.system(size: 13)).multilineTextAlignment(.center) }
            Button("Choose a file") { choosing = true }.buttonStyle(PillButton(prominent: true))
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 330)
        .background(hovering ? Theme.red : Theme.tile, in: .rect(cornerRadius: 26, style: .continuous))
        .scaleEffect(hovering ? 1.015 : 1)
        .contentShape(.rect)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, url.isFileURL else { return false }
            start(url)
            return true
        } isTargeted: { hovering = $0 }
        .animation(.spring(response: 0.35, dampingFraction: 0.65), value: hovering)
        .entrance(1)
    }
}

/// Columns of dots that swell when a file is held over them.
private struct DotWave: View, Animatable {
    var strength: Double
    init(lively: Bool) { strength = lively ? 1 : 0.42 }
    var animatableData: Double {
        get { strength }
        set { strength = newValue }
    }

    var body: some View {
        Canvas { canvas, size in
            let columns = 25, rows = 7
            let pitch = size.width / CGFloat(columns)
            for x in 0..<columns {
                let shape = 0.35 + 0.65 * abs(sin(Double(x) * 0.62) * cos(Double(x) * 0.23))
                let reach = shape * strength * Double(rows)
                for y in 0..<rows {
                    let lit = abs(Double(y) - Double(rows - 1) / 2) * 2 < max(1, reach)
                    canvas.fill(Circle().path(in: CGRect(x: CGFloat(x) * pitch + 2, y: CGFloat(y) * pitch + 1, width: 7, height: 7)),
                                with: .color(.white.opacity(lit ? 1 : 0.1)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct DotProgress: View {
    let fraction: Double

    var body: some View {
        Canvas { canvas, size in
            let count = 48
            let pitch = size.width / CGFloat(count)
            let reached = Int((fraction * Double(count)).rounded(.up))
            for i in 0..<count {
                canvas.fill(Circle().path(in: CGRect(x: CGFloat(i) * pitch, y: 0, width: 7, height: 7)),
                            with: .color(i < reached ? (i == reached - 1 ? Theme.red : .white) : .white.opacity(0.16)))
            }
        }
        .frame(height: 7)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(fraction * 100)) percent")
    }
}

struct SettingsPage: View {
    @AppStorage(DisplayStyle.setting) private var style = DisplayStyle.automatic
    @AppStorage(TidyUp.setting) private var tidyUp = true
    @AppStorage(Command.setting) private var commands = true

    var body: some View {
        VStack(spacing: 14) {
            PageTitle(title: "Settings", detail: "Changes apply the next time you dictate.")
            Tile(title: "Where it appears") {
                HStack(spacing: 12) {
                    ForEach(DisplayStyle.allCases, id: \.self) { StyleChoice(style: $0, chosen: $style) }
                }
                Caption("Automatic uses the notch if your Mac has one, and a pill below the menu bar if it doesn’t.")
            }
            Tile(title: "Tidy-up") {
                toggle($tidyUp, "Take out ums, stumbles and corrections",
                       "“Um, let’s meet at 2, actually 3” becomes “Let’s meet at 3”. English only.")
            }
            Tile(title: "Voice commands") {
                toggle($commands, "Start with “Murmur” to give a command", "Anything it doesn’t recognise is typed as normal.")
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                    example("Murmur, open Safari", "Opens an app")
                    example("Murmur, make this shorter", "Rewrites the text you’ve selected")
                    example("Murmur, translate this to French", "So does this")
                    example("Murmur, search for train times", "Searches the web in your browser")
                    example("Murmur, undo that", "Also copy, paste, cut, redo and select all")
                    example("Murmur, volume down", "Also mute, play, pause and next song")
                }
                if !Rewriter.isAvailable {
                    Caption("Rewriting needs macOS 26 or later with Apple Intelligence switched on. Everything else works without it.")
                }
            }
            Tile(title: "Keys") {
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                    example("Tap right Option", "Start talking, or stop and paste")
                    example("Double-tap right Option", "Say a note")
                    example("Enter", "Stop, paste and send")
                    example("Esc", "Cancel")
                }
            }
        }
    }

    private func toggle(_ isOn: Binding<Bool>, _ title: String, _ detail: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .medium))
                Caption(detail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch).tint(Theme.red)
    }

    private func example(_ left: String, _ right: String) -> some View {
        GridRow {
            Text(left).font(.system(size: 13, weight: .medium))
            Caption(right)
        }
    }
}

/// A tiny screen showing where Murmur will appear.
private struct StyleChoice: View {
    let style: DisplayStyle
    @Binding var chosen: DisplayStyle

    var body: some View {
        let isOn = chosen == style
        Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { chosen = style } } label: {
            VStack(spacing: 10) {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: Theme.sky(hour: 12), startPoint: .top, endPoint: .bottom))
                    switch style {
                    case .automatic:
                        HStack(alignment: .top, spacing: 26) {
                            UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6).frame(width: 54, height: isOn ? 24 : 9)
                            Capsule().frame(width: 54, height: isOn ? 18 : 10).padding(.top, 9)
                        }
                    case .notch:
                        UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8).frame(width: isOn ? 92 : 50, height: isOn ? 32 : 10)
                    case .pill:
                        Capsule().frame(width: isOn ? 92 : 50, height: isOn ? 24 : 12).padding(.top, 11)
                    }
                }
                .foregroundStyle(.black)
                .frame(height: 86)
                Text(style.name).font(.system(size: 13, weight: .medium))
            }
            .padding(10)
            .background(.white.opacity(isOn ? 0.14 : 0.04), in: .rect(cornerRadius: 18, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(isOn ? 0.9 : 0), lineWidth: 1.5) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private extension DisplayStyle {
    var name: String { switch self { case .automatic: "Automatic"; case .notch: "Notch"; case .pill: "Floating pill" } }
}
