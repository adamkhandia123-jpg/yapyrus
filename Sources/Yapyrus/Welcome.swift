import SwiftUI

/// First run: say hello, get the two permissions, and try it for real.
struct Welcome: View {
    let setup: Setup
    let clash: KeyClash
    @AppStorage(TalkKey.setting) private var key = TalkKey.rightOption
    let finish: () -> Void
    @State private var step = Step.hello
    @State private var forwards = true
    @State private var spoken = ""
    /// Suggested the first time. After that it shows what you chose.
    @State private var atLogin = UserDefaults.standard.bool(forKey: Welcome.setting) ? LoginItem.isOn : true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let setting = "welcomed"

    enum Step: Int, CaseIterable { case hello, microphone, accessibility, attempt, done }

    var body: some View {
        ZStack {
            DotSky(active: true)
            // Quietens the dots behind the words.
            LinearGradient(colors: [.black.opacity(0.5), .black.opacity(0.12)], startPoint: .leading, endPoint: .trailing)
            VStack(alignment: .leading, spacing: 0) {
                progress
                Spacer()
                page
                    .id(step)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .offset(x: forwards ? 90 : -90).combined(with: .opacity),
                        removal: .offset(x: forwards ? -90 : 90).combined(with: .opacity)))
                Spacer()
                buttons
            }
            .padding(.horizontal, 56).padding(.top, 58).padding(.bottom, 40)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onChange(of: setup.microphone) { moveOn(from: .microphone) }
        .onChange(of: setup.accessibility) { moveOn(from: .accessibility) }
    }

    private var progress: some View {
        HStack(spacing: 7) {
            ForEach(Step.allCases, id: \.self) { item in
                Capsule().fill(item == step ? Theme.red : .white.opacity(item.rawValue < step.rawValue ? 1 : 0.35))
                    .frame(width: item == step ? 30 : 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .hello:
            VStack(alignment: .leading, spacing: 26) {
                Hello()
                words("Talk, and your Mac types.", "It works offline, and nothing you say ever leaves this Mac. Two quick switches and you’re ready.")
            }
        case .microphone:
            VStack(alignment: .leading, spacing: 26) {
                words("First, let it hear you", "Yapyrus listens only while you’re dictating. The sound is never saved.")
                if setup.microphone { MicrophoneTest() } else { Button("Allow microphone", action: setup.openMicrophone).buttonStyle(BigButton()) }
            }
        case .accessibility:
            VStack(alignment: .leading, spacing: 26) {
                words("Then, let it type for you", "macOS calls this Accessibility. Press the button, choose Open System Settings, and a guide will show you the one switch to press.")
                if setup.accessibility { ready("That’s on") } else { Button("Allow typing", action: setup.openAccessibility).buttonStyle(BigButton()) }
            }
        case .attempt: Practice(text: $spoken, ready: setup.ready, clash: clash, key: key)
        case .done:
            VStack(alignment: .leading, spacing: 26) {
                words("You’re all set", "Tap \(key.name) in any app and start talking.")
                VStack(alignment: .leading, spacing: 14) {
                    tip("Enter", "sends what you said")
                    tip("The same key", "pastes it without sending")
                    tip("That key twice", "saves a note")
                    tip("“Papyrus, open Safari”", "gives a command")
                }
                Toggle("Open Yapyrus when I log in", isOn: $atLogin).toggleStyle(.switch).tint(Theme.red).font(.system(size: 16))
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            if step != .hello { Button("Back") { go(-1) }.buttonStyle(PillButton(overPicture: true)) }
            Spacer()
            if step == .done {
                Button("Start using Yapyrus") {
                    if atLogin != LoginItem.isOn { _ = LoginItem.set(atLogin) }
                    finish()
                }.buttonStyle(BigButton()).keyboardShortcut(.defaultAction)
            } else {
                let waiting = (step == .microphone && !setup.microphone) || (step == .accessibility && !setup.accessibility) || (step == .attempt && spoken.isEmpty)
                if waiting {
                    Button("Skip for now") { go(1) }.buttonStyle(PillButton(overPicture: true))
                } else {
                    Button(step == .hello ? "Get started" : "Continue") { go(1) }.buttonStyle(BigButton())
                }
            }
        }
    }

    private func words(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 46, weight: .light)).accessibilityAddTraits(.isHeader)
            Text(detail).font(.system(size: 17)).lineSpacing(3).foregroundStyle(.white.opacity(0.92))
        }
        .frame(maxWidth: 560, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func ready(_ text: String) -> some View {
        Label(text, systemImage: "checkmark.circle.fill").font(.system(size: 17, weight: .medium)).transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    private func tip(_ key: String, _ what: String) -> some View {
        HStack(spacing: 12) {
            Text(key).font(.system(size: 14, weight: .medium)).padding(.horizontal, 12).padding(.vertical, 7)
                .background(.black.opacity(0.55), in: .rect(cornerRadius: 10, style: .continuous))
            Text(what).font(.system(size: 16))
        }
    }

    private func go(_ by: Int) {
        guard let next = Step(rawValue: step.rawValue + by) else { return }
        forwards = by > 0
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.5, dampingFraction: 0.82)) { step = next }
    }

    /// Carries on by itself shortly after a permission is switched on.
    private func moveOn(from waiting: Step) {
        guard step == waiting, waiting == .accessibility ? setup.accessibility : setup.microphone else { return }
        Task {
            // Long enough to see the microphone working.
            try? await Task.sleep(for: .milliseconds(waiting == .microphone ? 3500 : 1100))
            if step == waiting { go(1) }
        }
    }
}

struct BigButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .medium)).foregroundStyle(.black)
            .padding(.horizontal, 24).padding(.vertical, 13)
            .background(Theme.paper, in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

/// The word "hello", one letter at a time.
private struct Hello: View {
    @State private var letters = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DotText(text: String("hello".prefix(letters)), dot: 13, gap: 4.4)
            .frame(height: 125, alignment: .leading)
            .accessibilityHidden(true)
            .task {
                for count in 1...5 {
                    if !reduceMotion { try? await Task.sleep(for: .milliseconds(count == 1 ? 450 : 130)) }
                    letters = count
                }
            }
    }
}

/// Shows the microphone working, before anything depends on it.
private struct MicrophoneTest: View {
    @State private var recorder = Recorder()
    @State private var track = LevelTrack()
    @State private var closed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("That’s on. Say something and watch.", systemImage: "checkmark.circle.fill").font(.system(size: 17, weight: .medium))
            Waveform(track: track).frame(width: 420, height: 64)
                .padding(18)
                .background(.black.opacity(0.55), in: .rect(cornerRadius: 26, style: .continuous))
                .accessibilityHidden(true)
        }
        .task {
            track.source = { [recorder] in CGFloat(recorder.level) }
            try? await recorder.start()
        }
        .onDisappear { Task { _ = await recorder.stop() } }
        // Closing the window doesn't count as disappearing, and mustn't leave the microphone on.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in
            closed = true
            Task { _ = await recorder.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            guard closed else { return }
            closed = false
            Task { try? await recorder.start() }
        }
    }
}

private struct Practice: View {
    @Binding var text: String
    let ready: Bool
    let clash: KeyClash
    let key: TalkKey
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text(text.isEmpty ? "Now you try" : "That’s it!").font(.system(size: 46, weight: .light)).contentTransition(.opacity)
                Text(ready ? "Tap \(key.name), say “Hello there”, then tap it again."
                           : "This needs the microphone and Accessibility. Go back to switch them on, or skip for now.")
                    .font(.system(size: 17)).foregroundStyle(.white.opacity(0.92))
            }
            HStack(alignment: .top, spacing: 16) {
                TextField("", text: $text, prompt: Text("Your words will land here").foregroundStyle(.black.opacity(0.5)), axis: .vertical)
                    .textFieldStyle(.plain).font(.system(size: 20)).foregroundStyle(.black).lineLimit(3, reservesSpace: true)
                    .focused($focused)
                    .padding(20)
                    .frame(maxWidth: 520)
                    .background(Theme.paper, in: .rect(cornerRadius: 26, style: .continuous))
                if text.isEmpty { PressingKey(key: key) }
            }
            if let app = clash.culprit {
                ClashAdvice(app: app).padding(16).frame(maxWidth: 520, alignment: .leading)
                    .background(Theme.red, in: .rect(cornerRadius: 18, style: .continuous)).transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: text.isEmpty)
        .onAppear { focused = true }
    }
}

/// A key that keeps pressing itself, to show what to do.
private struct PressingKey: View {
    let key: TalkKey
    @State private var pressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        KeyCap(key: key, color: pressed ? Theme.red : Color(white: 0.1))
            .scaleEffect(pressed ? 1.25 : 1.4)
            .padding(18)
            .task {
                while !reduceMotion, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(1500))
                    withAnimation(.spring(response: 0.18, dampingFraction: 0.7)) { pressed = true }
                    try? await Task.sleep(for: .milliseconds(170))
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { pressed = false }
                }
            }
    }
}
