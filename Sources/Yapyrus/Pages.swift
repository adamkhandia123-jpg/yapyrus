import SwiftUI
import UniformTypeIdentifiers

struct PageTitle: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 40, weight: .light))
            Text(detail).font(.system(size: 14)).foregroundStyle(Theme.quiet).frame(maxWidth: 820, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 10)
        .entrance(0)
    }
}

struct Field: View {
    let label: String
    let example: String
    @Binding var text: String
    var submit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Caption(label)
            TextField("", text: $text, prompt: Text(example).foregroundStyle(.white.opacity(0.5)))
                .textFieldStyle(.plain).font(.system(size: 14))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.white.opacity(0.07), in: .rect(cornerRadius: 12))
                .accessibilityLabel(label)
                .onSubmit(submit)
        }
    }
}

struct WordsPage: View {
    let words: Words
    @AppStorage(Command.nameSetting) private var name = ""
    @State private var say = ""
    @State private var type = ""
    @State private var does = false
    @State private var problem: String?
    @Environment(\.room) private var room

    var body: some View {
        VStack(spacing: 14) {
            PageTitle(title: "Words", detail: "Fix a name it gets wrong, say a short phrase to type something longer, or make a command of your own.")
            let side = room.isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 12)) : AnyLayout(VStackLayout(spacing: 14))
            side {
            Tile(title: "Add") {
                Choices(options: [(false, "Type something"), (true, "Do something")], chosen: $does)
                HStack(alignment: .bottom, spacing: 12) {
                    Field(label: "When I say", example: does ? "movie time" : "my address", text: $say, submit: add)
                    Image(systemName: "arrow.right").foregroundStyle(Theme.quiet).padding(.bottom, 9)
                    Field(label: does ? "Do this" : "Type", example: does ? "open TV and make it full screen" : "12 Example Street, London", text: $type, submit: add)
                    Button("Add", action: add).buttonStyle(PillButton(prominent: true)).padding(.bottom, 3)
                        .disabled(say.isEmpty || type.isEmpty)
                }
                if let problem { Text(problem).font(.system(size: 13, weight: .medium)) }
                else if does || !room.isWide { if does { Caption("Write it the way you’d say it, without the name. Join up to five things with “and”. All the commands are in Settings.") } }
                if room.isWide {
                    Rectangle().fill(.white.opacity(0.1)).frame(height: 1).padding(.vertical, 6)
                    Text("Ideas to start from").font(.system(size: 20, weight: .light))
                    VStack(spacing: 0) {
                        ForEach(Self.ideas, id: \.say) { idea in
                            Button { does = idea.does; say = idea.say; type = idea.type } label: {
                                HStack(spacing: 12) {
                                    Text(idea.say).font(.system(size: 15, weight: .medium)).frame(width: 150, alignment: .leading)
                                    Image(systemName: idea.does ? "bolt.fill" : "arrow.right").font(.system(size: 11)).foregroundStyle(Theme.quiet).frame(width: 14)
                                    Text(idea.type).font(.system(size: 14)).foregroundStyle(Theme.quiet).lineLimit(1)
                                    Spacer(minLength: 0)
                                    Image(systemName: "plus").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.quiet)
                                }
                                .padding(.vertical, 11 * room.scale).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Tile(title: "Your words") {
                if words.entries.isEmpty { Caption("Nothing added yet.") }
                VStack(spacing: 0) {
                    ForEach(words.entries) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(entry.say).fontWeight(.medium).frame(width: 180, alignment: .leading)
                            Image(systemName: entry.isCommand == true ? "bolt.fill" : "arrow.right").font(.system(size: 11)).foregroundStyle(Theme.quiet)
                                .accessibilityLabel(entry.isCommand == true ? "does" : "types")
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
            .frame(minHeight: room.isWide ? room.size.height - 290 : nil)
            }
        }
        .animation(.smooth(duration: 0.25), value: words.entries)
        .animation(.smooth(duration: 0.2), value: does)
        .onChange(of: does) { problem = nil }
    }

    private static let ideas: [(say: String, type: String, does: Bool)] = [
        ("my email", "name@example.com", false),
        ("sign off", "Thanks, and speak soon.", false),
        ("on my way", "On my way now, there in ten minutes.", false),
        ("movie time", "open TV and make it full screen", true),
        ("work mode", "put Safari on the left and Notes on the right", true),
        ("quiet please", "mute", true),
        ("fresh page", "new tab", true),
    ]

    private func add() {
        guard !say.isEmpty, !type.isEmpty else { return }
        if does, Command.known(type) == nil {
            problem = "Yapyrus doesn’t know how to do that yet. Try something like “open Safari and put it on the left”."
            return
        }
        words.add(say: say, type: type, isCommand: does)
        problem = nil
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
    @Environment(\.room) private var room

    var body: some View {
        VStack(spacing: 14) {
            PageTitle(title: "Files", detail: "Turn a recording or video into text. Yapyrus can only read the file you pick, and nothing leaves your Mac.")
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
            DotWave(lively: hovering).frame(width: 300, height: 84).scaleEffect(room.scale).frame(width: 300 * room.scale, height: 84 * room.scale)
            Text(hovering ? "Let go to start" : "Drop a file here").font(.system(size: 22 * room.scale, weight: .light))
            if let message { Text(message).font(.system(size: 13)).multilineTextAlignment(.center) }
            Button("Choose a file") { choosing = true }.buttonStyle(PillButton(prominent: true))
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: max(330, room.size.height - 290))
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

