import SwiftUI

struct SettingsPage: View {
    let clash: KeyClash
    let modelChanged: () -> Void
    let wakeChanged: () -> Void
    let brief: () -> Void
    let welcomeAgain: () -> Void
    @AppStorage(DisplayStyle.setting) private var style = DisplayStyle.automatic
    @AppStorage(TalkKey.setting) private var key = TalkKey.rightOption
    @AppStorage(SpeechModel.setting) private var speech = SpeechModel.english
    @AppStorage(Rewriter.setting) private var rewriteWith = ""
    @AppStorage(TidyUp.setting) private var tidyUp = true
    @AppStorage(Command.setting) private var commands = true
    @AppStorage(Wake.clapsSetting) private var claps = false
    @AppStorage(Wake.wordsSetting) private var wakeWords = false
    @AppStorage(Wake.phraseSetting) private var phrase = ""
    @AppStorage(Command.nameSetting) private var name = ""
    @AppStorage(DoubleTap.setting) private var doubleTap = DoubleTap.note
    @AppStorage(Assistant.calendarSetting) private var useCalendar = false
    @State private var localModel: String?
    @State private var looked = false
    @Environment(\.room) private var room
    @State private var atLogin = LoginItem.isOn
    @State private var loginProblem = false

    var body: some View {
        VStack(spacing: 12) {
            PageTitle(title: "Settings", detail: "Changes apply the next time you dictate.")
            if room.isWide {
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 12) { keyTile; lookTile; modelTiles; startTile; tidyTile }.fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 12) { wakeTile; updateTile; commandTile }.fixedSize(horizontal: false, vertical: true)
                }
            } else {
                keyTile; startTile; lookTile; modelTiles; wakeTile; updateTile; tidyTile; commandTile
            }
            HStack(spacing: 10) {
                Button("Show the welcome again", action: welcomeAgain).buttonStyle(PillButton())
                Button("Report a problem", action: Project.reportProblem).buttonStyle(PillButton())
            }
            .padding(.top, 6)
        }
        .onChange(of: speech) { modelChanged() }
        .onChange(of: key) { clash.forget() }
        .onAppear { atLogin = LoginItem.isOn }
        .onChange(of: atLogin) {
            guard atLogin != LoginItem.isOn else { return }
            loginProblem = !LoginItem.set(atLogin)
            if loginProblem { atLogin = LoginItem.isOn }
        }
        .onChange(of: claps) { wakeChanged() }
        .onChange(of: wakeWords) { wakeChanged() }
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

    private var keyTile: some View {
        Tile(title: "Your key") {
            Choices(options: TalkKey.allCases.map { ($0, $0.name.prefix(1).uppercased() + $0.name.dropFirst()) }, chosen: $key)
            KeyStatus(clash: clash)
            HStack(spacing: 12) {
                Text("Two taps").font(.system(size: 14, weight: .medium))
                Choices(options: DoubleTap.allCases.map { ($0, $0.name) }, chosen: $doubleTap)
            }
            if let app = clash.culprit { ClashAdvice(app: app) }
            Caption("While you’re talking, Enter sends, \(key.name) pastes, and Esc cancels.")
        }
    }

    private var startTile: some View {
        Tile(title: "Starting up") {
            toggle($atLogin, "Open when I log in", loginProblem
                ? "macOS didn’t allow that. You can add Yapyrus yourself in System Settings > General > Login Items."
                : "So your key works as soon as your Mac starts. It opens quietly in the menu bar.")
        }
    }

    private var lookTile: some View {
        Tile(title: "Where it appears") {
            StyleGrid(chosen: $style)
            Caption(style.detail)
        }
    }

    private var modelTiles: some View {
        HStack(alignment: .top, spacing: 12) {
            Tile(title: "Speech model") {
                Choices(options: SpeechModel.allCases.map { ($0, $0.name) }, chosen: $speech)
                Caption(speech.folder == nil
                    ? "This one isn’t on your Mac yet, so English is used. The guide on GitHub shows how to add it."
                    : speech == .english ? "The most accurate for English." : "English and 24 other European languages.")
            }
            Tile(title: "Rewrite with") {
                Choices(options: [("", "Apple")] + LocalAI.allCases.map { ($0.rawValue, $0.name) }, chosen: $rewriteWith)
                Caption(rewriteDetail)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var wakeTile: some View {
        Tile(title: "Wake it by voice") {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "mic.slash.fill").font(.system(size: 15)).frame(width: 34, height: 34).background(Theme.paper, in: .circle).foregroundStyle(.black)
                VStack(alignment: .leading, spacing: 4) {
                    Text("“Siri, wake Yapyrus”").font(.system(size: 14, weight: .medium))
                    Caption("The private way. Apple’s Siri does the listening, and Yapyrus’s microphone stays off until you call it. "
                        + "Also try “Siri, Yapyrus update”. To use words of your own, make a shortcut in the Shortcuts app and give it any name.")
                    Button("Open Shortcuts") { NSWorkspace.shared.open(URL(string: "shortcuts://")!) }.buttonStyle(PillButton()).padding(.top, 4)
                }
            }
            Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
            Caption("These two keep the microphone on, so macOS shows its orange dot. Only Apple’s own apps can listen without it. "
                + "Everything is checked on this Mac and thrown away, and it rests when your Mac is locked.")
            toggle($wakeWords, "Say your own wake words", "Then carry on: “\(shownPhrase), what time is it?”")
            if wakeWords { Field(label: "Wake words", example: Wake.usualPhrase, text: $phrase).frame(maxWidth: 300) }
            toggle($claps, "Clap twice", "Then just talk. It stops listening when you do.")
        }
    }

    private var updateTile: some View {
        Tile(title: "Your update") {
            toggle($useCalendar, "Include my calendar and reminders", "Adds what’s left today when you say “Wake up, daddy’s home” or “What’s happening today?”")
            Button("Hear it now", action: brief).buttonStyle(PillButton())
        }
    }

    private var tidyTile: some View {
        Tile(title: "Tidy-up") {
            toggle($tidyUp, "Take out ums, stumbles and corrections", "“Um, let’s meet at 2, actually 3” becomes “Let’s meet at 3”. English only.")
        }
    }

    private var commandTile: some View {
        Tile(title: "Voice commands") {
            toggle($commands, "Start with “\(shownName)” to give a command", "Anything it doesn’t recognise is typed as normal. Add commands of your own in Words.")
            Field(label: "What to call it", example: Command.usualName, text: $name).frame(maxWidth: 300)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                example("\(shownName), open Safari", "Opens an app")
                example("\(shownName), put Safari on the left and Notes on the right", "Arranges your windows")
                example("\(shownName), click Send", "Presses a button by its name")
                example("\(shownName), what’s happening today?", "Tells you about your day, out loud")
                example("\(shownName), make this shorter", "Rewrites the text you’ve selected")
                example("\(shownName), run Morning Lights", "Runs your own shortcut from the Shortcuts app")
                example("\(shownName), search for train times", "Searches the web in your browser")
                example("\(shownName), undo that", "Also copy, paste, cut, redo and select all")
                example("\(shownName), volume down", "Also mute, play, pause and next song")
            }
        }
    }

    private var shownName: String { name.contains(where: \.isLetter) ? name : Command.usualName }
    private var shownPhrase: String { phrase.contains(where: \.isLetter) ? phrase : Wake.usualPhrase }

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
struct Choices<Value: Hashable>: View {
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
