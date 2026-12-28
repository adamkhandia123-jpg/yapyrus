import SwiftUI
import UniformTypeIdentifiers

enum Page: String, CaseIterable {
    case home = "Home", words = "Words", files = "Files", settings = "Settings"
}

@MainActor @Observable
final class Navigator { var page = Page.home }

struct MainView: View {
    @Bindable var navigator: Navigator
    let store: StatsStore
    let setup: Setup
    let history: History
    let words: Words
    let files: FileTranscriber
    let notes: Notes
    let openNotes: () -> Void
    @Namespace private var tabs

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(Page.allCases, id: \.self) { page in
                    Button { navigator.page = page } label: {
                        Text(page.rawValue).font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .background {
                                if navigator.page == page {
                                    Capsule().fill(.white.opacity(0.18)).matchedGeometryEffect(id: "tab", in: tabs)
                                }
                            }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(navigator.page == page ? .isSelected : [])
                }
            }
            .padding(3)
            .background(.black.opacity(0.2), in: .capsule)
            .padding(.top, 10).padding(.bottom, 8)
            .animation(.smooth(duration: 0.25), value: navigator.page)

            ScrollView {
                Group {
                    switch navigator.page {
                    case .home: HomePage(store: store, setup: setup, history: history, openNotes: openNotes)
                    case .words: WordsPage(words: words)
                    case .files: FilesPage(files: files, notes: notes)
                    case .settings: SettingsPage()
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 24)
                .frame(maxWidth: 1000)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
            .id(navigator.page)
        }
        .ignoresSafeArea(edges: .top)
        .foregroundStyle(.white)
        .frame(minWidth: 820, minHeight: 560)
        .background { Sky() }
        .environment(\.colorScheme, .dark)
    }
}

private struct PageTitle: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.system(size: 28, weight: .regular))
            Text(detail).font(.system(size: 14)).foregroundStyle(Theme.quiet).multilineTextAlignment(.center)
        }
        .frame(maxWidth: 520)
        .padding(.top, 22).padding(.bottom, 14)
    }
}

private struct WordsPage: View {
    let words: Words
    @State private var say = ""
    @State private var type = ""

    var body: some View {
        VStack(spacing: 14) {
            PageTitle(title: "Words", detail: "Teach Murmur names it gets wrong, or say a short phrase to type something longer.")
            Card(title: "Add", symbol: "plus") {
                HStack(alignment: .bottom, spacing: 12) {
                    field("When I say", "my address", $say)
                    Image(systemName: "arrow.right").foregroundStyle(Theme.quiet).padding(.bottom, 9)
                    field("Type", "12 Example Street, London", $type)
                    Button("Add", action: add).buttonStyle(PillButton()).padding(.bottom, 5)
                        .disabled(say.isEmpty || type.isEmpty).opacity(say.isEmpty || type.isEmpty ? 0.5 : 1)
                }
            }
            Card(title: "Your words", symbol: "text.book.closed") {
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
            TextField("", text: text, prompt: Text(example).foregroundStyle(.white.opacity(0.45)))
                .textFieldStyle(.plain).font(.system(size: 14))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.black.opacity(0.22), in: .rect(cornerRadius: 10))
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

private struct FilesPage: View {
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
                Card(title: "Listening", symbol: "waveform") {
                    Text(name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                    DotProgress(fraction: fraction)
                    HStack {
                        Caption("Long recordings can take a minute or two.")
                        Spacer()
                        Button("Cancel") { files.reset() }.buttonStyle(PillButton())
                    }
                }
            case .done(let name, let text):
                Card(title: name, symbol: "doc.text") {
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
        VStack(spacing: 14) {
            Image(systemName: "waveform").font(.system(size: 34, weight: .light))
            Text(hovering ? "Let go to start" : "Drop a file here").font(.system(size: 17, weight: .medium))
            if let message { Text(message).font(.system(size: 13)).multilineTextAlignment(.center) }
            Button("Choose a file") { choosing = true }.buttonStyle(PillButton())
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 260)
        .background(.black.opacity(hovering ? 0.34 : 0.2), in: .rect(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(.white.opacity(hovering ? 0.8 : 0.35), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 8]))
        }
        .contentShape(.rect)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, url.isFileURL else { return false }
            start(url)
            return true
        } isTargeted: { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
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

private struct SettingsPage: View {
    @AppStorage(DisplayStyle.setting) private var style = DisplayStyle.automatic
    @AppStorage(TidyUp.setting) private var tidyUp = true
    @AppStorage(Command.setting) private var commands = true

    var body: some View {
        VStack(spacing: 14) {
            PageTitle(title: "Settings", detail: "Changes apply the next time you dictate.")
            Card(title: "Where it appears", symbol: "macbook") {
                Picker("Where it appears", selection: $style) {
                    Text("Automatic").tag(DisplayStyle.automatic)
                    Text("Notch").tag(DisplayStyle.notch)
                    Text("Floating pill").tag(DisplayStyle.pill)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                Caption("Automatic uses the notch if your Mac has one, and a pill below the menu bar if it doesn’t.")
            }
            Card(title: "Tidy-up", symbol: "wand.and.sparkles") {
                toggle($tidyUp, "Take out ums, stumbles and corrections",
                       "“Um, let’s meet at 2, actually 3” becomes “Let’s meet at 3”. English only.")
            }
            Card(title: "Voice commands", symbol: "mic") {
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
            Card(title: "Keys", symbol: "keyboard") {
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
