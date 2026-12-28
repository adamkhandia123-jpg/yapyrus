import SwiftUI

struct SettingsPage: View {
    let clash: KeyClash
    let modelChanged: () -> Void
    let clapsChanged: () -> Void
    let brief: () -> Void
    let welcomeAgain: () -> Void
    @AppStorage(DisplayStyle.setting) private var style = DisplayStyle.automatic
    @AppStorage(TalkKey.setting) private var key = TalkKey.rightOption
    @AppStorage(SpeechModel.setting) private var speech = SpeechModel.english
    @AppStorage(Rewriter.setting) private var rewriteWith = ""
    @AppStorage(TidyUp.setting) private var tidyUp = true
    @AppStorage(Command.setting) private var commands = true
    @AppStorage(ClapListener.setting) private var claps = false
    @AppStorage(Assistant.calendarSetting) private var useCalendar = false
    @State private var localModel: String?
    @State private var looked = false

    var body: some View {
        VStack(spacing: 12) {
            PageTitle(title: "Settings", detail: "Changes apply the next time you dictate.")
            Tile(title: "Your key") {
                Choices(options: TalkKey.allCases.map { ($0, $0.name.prefix(1).uppercased() + $0.name.dropFirst()) }, chosen: $key)
                KeyStatus(clash: clash)
                if let app = clash.culprit { ClashAdvice(app: app) }
                Caption("While you’re talking, Enter sends, \(key.name) pastes, and Esc cancels.")
            }
            Tile(title: "Where it appears") {
                StyleGrid(chosen: $style)
                Caption(style.detail)
            }
            HStack(alignment: .top, spacing: 12) {
                Tile(title: "Speech model") {
                    Choices(options: SpeechModel.allCases.map { ($0, $0.name) }, chosen: $speech)
                    Caption(speech.folder == nil
                        ? "This one isn’t on your Mac yet. Run ./install.sh --languages from the project folder to add it. English is used until then."
                        : speech == .english ? "The most accurate for English." : "English and 24 other European languages.")
                }
                Tile(title: "Rewrite with") {
                    Choices(options: [("", "Apple")] + LocalAI.allCases.map { ($0.rawValue, $0.name) }, chosen: $rewriteWith)
                    Caption(rewriteDetail)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Tile(title: "Assistant") {
                toggle($claps, "Clap twice to wake it", "Then just talk: “Wake up, daddy’s home”, “What time is it?” or “Open Safari”. It stops listening when you stop talking. "
                    + "To hear claps, the Mac’s microphone stays on while this is switched on. Each scrap of sound is checked for a clap and thrown away.")
                toggle($useCalendar, "Include my calendar and reminders", "Adds what’s left today to your spoken update.")
                Button("Hear today’s update", action: brief).buttonStyle(PillButton())
            }
            Tile(title: "Tidy-up") {
                toggle($tidyUp, "Take out ums, stumbles and corrections", "“Um, let’s meet at 2, actually 3” becomes “Let’s meet at 3”. English only.")
            }
            Tile(title: "Voice commands") {
                toggle($commands, "Start with “Papyrus” to give a command", "Anything it doesn’t recognise is typed as normal.")
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                    example("Papyrus, open Safari", "Opens an app")
                    example("Papyrus, put Safari on the left and Notes on the right", "Arranges your windows")
                    example("Papyrus, click Send", "Presses a button by its name")
                    example("Papyrus, what’s happening today?", "Tells you about your day, out loud")
                    example("Papyrus, make this shorter", "Rewrites the text you’ve selected")
                    example("Papyrus, run Morning Lights", "Runs your own shortcut from the Shortcuts app")
                    example("Papyrus, search for train times", "Searches the web in your browser")
                    example("Papyrus, undo that", "Also copy, paste, cut, redo and select all")
                    example("Papyrus, volume down", "Also mute, play, pause and next song")
                }
            }
            Button("Show the welcome again", action: welcomeAgain).buttonStyle(PillButton()).padding(.top, 6)
        }
        .onChange(of: speech) { modelChanged() }
        .onChange(of: key) { clash.forget() }
        .onChange(of: claps) { clapsChanged() }
        .onChange(of: useCalendar) {
            guard useCalendar else { return }
            Task { if await !Assistant.askForCalendar() { useCalendar = false } }
        }
        .task(id: rewriteWith) {
            looked = false
            localModel = await LocalAI(rawValue: rewriteWith)?.model()
            looked = true
        }
    }

    private var rewriteDetail: String {
        guard let app = LocalAI(rawValue: rewriteWith) else {
            return Rewriter.hasAppleModel ? "Uses the AI built into your Mac."
                                          : "Needs macOS 26 or later with Apple Intelligence on. Or use a model of your own."
        }
        if let localModel { return "Ready. Using \(localModel) in \(app.name), on this Mac." }
        return looked ? "\(app.name) isn’t running, or its local server is off." : "Looking for \(app.name)…"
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

/// A row of pills with one chosen, and a highlight that slides between them.
private struct Choices<Value: Hashable>: View {
    let options: [(value: Value, name: String)]
    @Binding var chosen: Value
    @Namespace private var space

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isOn = option.value == chosen
                Button { withAnimation(.spring(response: 0.32, dampingFraction: 0.75)) { chosen = option.value } } label: {
                    Text(option.name).font(.system(size: 13, weight: .medium)).foregroundStyle(isOn ? .black : .white)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background { if isOn { Capsule().fill(Theme.paper).matchedGeometryEffect(id: "choice", in: space) } }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.white.opacity(0.08), in: .capsule)
    }
}

/// Tiny screens showing where Yapyrus will appear.
struct StyleGrid: View {
    @Binding var chosen: DisplayStyle

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
            ForEach(DisplayStyle.allCases, id: \.self) { style in
                let isOn = chosen == style
                Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) { chosen = style } } label: {
                    VStack(spacing: 8) {
                        TinyScreen(style: style, lively: isOn).frame(height: 72)
                        Text(style.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    }
                    .padding(8).padding(.bottom, 3)
                    .background(.white.opacity(isOn ? 0.16 : 0.04), in: .rect(cornerRadius: 17, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(.white.opacity(isOn ? 0.9 : 0), lineWidth: 1.5) }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

private struct TinyScreen: View {
    let style: DisplayStyle
    let lively: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: Theme.sky(hour: 12), startPoint: .top, endPoint: .bottom)
            Group {
                switch style {
                case .automatic:
                    HStack(alignment: .top, spacing: 12) {
                        notch(width: 34, height: lively ? 18 : 8)
                        Capsule().frame(width: 34, height: lively ? 13 : 8).padding(.top, 8)
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                case .notch: notch(width: lively ? 66 : 36, height: lively ? 25 : 8).frame(maxHeight: .infinity, alignment: .top)
                case .pill: Capsule().frame(width: lively ? 66 : 36, height: lively ? 19 : 9).padding(.top, 9).frame(maxHeight: .infinity, alignment: .top)
                case .bottom: Capsule().frame(width: lively ? 66 : 36, height: lively ? 19 : 9).padding(.bottom, 8).frame(maxHeight: .infinity, alignment: .bottom)
                case .cursor:
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.85))
                        Capsule().fill(.black.opacity(0.25)).frame(width: 26, height: 3).padding(8)
                        Rectangle().frame(width: 1.5, height: 9).padding(.leading, 37).padding(.top, 5)
                        Capsule().frame(width: lively ? 44 : 24, height: lively ? 15 : 9).padding(.leading, lively ? 18 : 26).padding(.top, 18)
                    }
                    .padding(.horizontal, 13).padding(.vertical, 11)
                case .orb: Circle().frame(width: lively ? 30 : 16).padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                case .edge: RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.red, lineWidth: lively ? 6 : 2.5)
                }
            }
            .foregroundStyle(.black)
        }
        .clipShape(.rect(cornerRadius: 10, style: .continuous))
    }

    private func notch(width: CGFloat, height: CGFloat) -> some View {
        UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6).frame(width: width, height: height)
    }
}

private extension DisplayStyle {
    var detail: String {
        switch self {
        case .automatic: "The notch if your Mac has one, and a pill if it doesn’t."
        case .notch: "Grows out of the notch."
        case .pill: "Drops in below the menu bar."
        case .bottom: "Rises from the bottom of the screen."
        case .cursor: "Pops up beside your text cursor. In apps that don’t share where that is, it uses Automatic."
        case .orb: "A small round button in the corner."
        case .edge: "The whole screen’s edge glows as you speak."
        }
    }
}
