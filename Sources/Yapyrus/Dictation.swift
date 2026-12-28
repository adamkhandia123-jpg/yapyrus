import FluidAudio
import AppKit
import AVFoundation

@MainActor
final class Dictation {
    private let model: PanelModel
    private let panel: NotchPanel
    private let recorder = Recorder()
    private let transcriber: Transcriber

    private(set) var mode: DictationMode = .idle { didSet { if mode != oldValue { onModeChange() } } }
    var onModeChange: () -> Void = {}
    private let history: History
    private let notes: Notes
    private let words: Words
    private let assistant: Assistant
    var onFinished: () -> Void = {}
    var onOpen: (Page?) -> Void = { _ in }
    private var sendWhenDone = false
    private var isNote = false { didSet { model.isNote = isNote } }
    private var isHandsFree = false
    private var heardWords = false
    private var session = 0
    private var reuse = BatchWindowReuseContext()
    /// Held during a dictation so macOS doesn't slow the app down to save power.
    private var activity: NSObjectProtocol?
    private var startup: Task<Void, Error>?

    init(model: PanelModel, panel: NotchPanel, transcriber: Transcriber, history: History, notes: Notes, words: Words, assistant: Assistant) {
        self.model = model
        self.panel = panel
        self.transcriber = transcriber
        self.history = history
        self.notes = notes
        self.words = words
        self.assistant = assistant
    }

    func handle(_ action: KeyAction) {
        switch (action, mode) {
        case (.toggle, .idle): begin()
        case (.toggle, .listening): finish(send: false)
        case (.note, .listening): secondTap()
        case (.send, .listening): finish(send: true)
        case (.send, .transcribing): sendWhenDone = true
        case (.cancel, .listening): cancel()
        case (.cancel, .answering), (.toggle, .answering): assistant.hush()
        default: break
        }
    }

    private func secondTap() {
        switch DoubleTap.chosen {
        case .note: isNote = true
        case .assistant:
            isHandsFree = true
            model.isCommand = true
        case .nothing: cancel()
        }
    }

    /// Listens without any keys, and stops by itself when you do.
    func startHandsFree() {
        guard mode == .idle else { return }
        begin(handsFree: true)
    }

    /// Something overheard while waiting to be woken. Usually it's nothing to do with Yapyrus, and is forgotten.
    func overheard(_ samples: [Float]) {
        guard mode == .idle else { return }
        Task {
            guard let heard = try? await transcriber.transcribe(samples), mode == .idle,
                  let rest = Wake.rest(of: heard, after: Wake.phrase) else { return }
            // "Wake up, daddy's home" says it all in one go.
            guard let command = words.command(for: rest) ?? Command.handsFree(rest) else { startHandsFree(); return }
            session += 1
            mode = .transcribing
            model.phase = .hidden
            panel.present()
            try? await Task.sleep(for: .milliseconds(20))
            let target = NSWorkspace.shared.frontmostApplication
            model.begin(for: target)
            model.isCommand = true
            model.phase = .transcribing
            _ = await perform(command, in: target)
            mode = .idle
        }
    }

    /// Gives the update without being asked out loud, for the button in Settings.
    func brief() {
        guard mode == .idle else { return }
        session += 1
        model.phase = .hidden
        panel.present()
        Task {
            try? await Task.sleep(for: .milliseconds(20))
            model.begin(for: nil)
            model.isCommand = true
            mode = .answering
            await speak(await assistant.today().briefing(home: false))
        }
    }

    func startNote() {
        guard mode == .idle else { return }
        begin(note: true)
    }

    private func begin(note: Bool = false, handsFree: Bool = false) {
        session += 1
        let current = session
        mode = .listening
        sendWhenDone = false
        isNote = note
        isHandsFree = handsFree
        model.track.source = { [recorder] in CGFloat(recorder.level) }
        reuse = BatchWindowReuseContext()
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "Dictating")
        }
        model.phase = .hidden
        panel.present()

        let permission = AVCaptureDevice.authorizationStatus(for: .audio)
        guard permission == .authorized else {
            mode = .idle
            show("Allow the microphone, then try again", for: 3)
            // macOS only asks once. After that, it has to be switched on in System Settings.
            if permission == .notDetermined { Task { _ = await AVCaptureDevice.requestAccess(for: .audio) } } else { Setup.open("Privacy_Microphone") }
            return
        }

        heardWords = false
        let startup = Task { try await recorder.start(session: current) }
        self.startup = startup
        Task {
            try? await Task.sleep(for: .milliseconds(20)) // lets the closed notch draw first, so it can grow
            guard session == current, mode == .listening else { return }
            model.begin(for: NSWorkspace.shared.frontmostApplication)
            model.isNote = isNote
            model.isCommand = handsFree
            do { try await startup.value } catch {
                guard session == current, mode == .listening else { return }
                mode = .idle
                show("No microphone found", for: 2.5)
                return
            }
            showWordsLive(session: current)
            let start = Date()
            var lastSound: Date?
            while session == current, mode == .listening {
                if isHandsFree {
                    if recorder.level > 0.42 { lastSound = .now }
                    if let lastSound { if -lastSound.timeIntervalSinceNow > 1.3 { finish(send: false); return } }
                    else if -start.timeIntervalSinceNow > 6 { cancel(); return }
                }
                // Probably started by accident, so don't leave the microphone on.
                if !heardWords, -start.timeIntervalSinceNow > 60 {
                    cancel(saying: "Nothing heard, so it stopped")
                    return
                }
                model.tick(since: start)
                model.follow(NSWorkspace.shared.frontmostApplication)
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// Keeps re-reading the recording as it grows, so the words appear while you speak.
    private func showWordsLive(session current: Int) {
        let reuse = reuse
        Task {
            var seen = 0
            var previous = ""
            var wasQuiet = false
            while session == current, mode == .listening {
                try? await Task.sleep(for: .milliseconds(450))
                let samples = recorder.soFar()
                guard session == current, mode == .listening,
                      samples.count - seen > 4_000, samples.count > 9_600 else { continue }
                // One more look after you pause confirms the last word; then it rests until you speak.
                let quiet = !samples[seen...].contains { abs($0) > 0.012 }
                seen = samples.count
                if quiet, wasQuiet { continue }
                wasQuiet = quiet
                guard let text = try? await transcriber.transcribe(samples, reuse: reuse),
                      session == current, mode == .listening, !text.isEmpty else { continue }
                heardWords = true
                let steady = LiveText.steady(text, previous: previous)
                previous = text
                if !isNote, !model.isCommand, Command.isOn, Command.isAddressed(steady) {
                    model.isCommand = true
                    Rewriter.warmUp()
                }
                if !steady.isEmpty { model.showLive(TidyUp.isOn ? TidyUp.apply(steady) : steady) }
            }
        }
    }

    private func cancel(saying message: String? = nil) {
        mode = .idle
        reuse = BatchWindowReuseContext()
        if let message { show(message, for: 2.5) } else { close(after: 0) }
        Task { [startup, session] in _ = try? await startup?.value; _ = await recorder.stop(session: session) }
    }

    private func finish(send: Bool) {
        mode = .transcribing
        sendWhenDone = send
        model.phase = .transcribing
        let target = NSWorkspace.shared.frontmostApplication
        model.follow(target)

        Task {
            defer {
                mode = .idle
                reuse = BatchWindowReuseContext() // it holds on to the sound
            }
            do {
                try await startup?.value
                let samples = await recorder.stop(session: session)
                let heard = try await transcriber.transcribe(samples, reuse: reuse)
                let tidy = TidyUp.isOn ? TidyUp.apply(heard) : heard
                if isHandsFree, tidy.isEmpty { close(after: 0); return }
                if !isNote, let command = command(in: tidy) {
                    model.isCommand = true
                    if await !perform(command, in: target) {
                        history.add(tidy, appID: target?.bundleIdentifier)
                    }
                    return
                }
                let text = words.apply(to: tidy)
                guard !text.isEmpty else { show("Didn’t catch that", for: 1.5); return }
                if isNote {
                    notes.add(text)
                    record(text, samples: samples, appID: Bundle.main.bundleIdentifier)
                    model.phase = .pasted
                    close(after: 0.9)
                    return
                }
                history.add(text, appID: target?.bundleIdentifier)

                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target?.processIdentifier else {
                    Paster.copy(text)
                    show("You switched apps. Text copied", for: 3)
                    return
                }
                Paster.paste(text)
                record(text, samples: samples, appID: target?.bundleIdentifier)
                // Give the app time to take the text before pressing Enter.
                try await Task.sleep(for: .milliseconds(180))
                let sameApp = NSWorkspace.shared.frontmostApplication?.processIdentifier == target?.processIdentifier
                if sendWhenDone, sameApp {
                    Paster.pressReturn()
                    model.phase = .sent
                } else {
                    model.phase = .pasted
                }
                close(after: 0.9)
            } catch {
                NSLog("Yapyrus: dictation failed: \(error)")
                show("Something went wrong. Try again", for: 2.5)
            }
        }
    }

    private func command(in said: String) -> Command? {
        if isHandsFree { return words.command(for: Command.request(in: said) ?? said) ?? Command.handsFree(said) }
        guard Command.isOn else { return nil }
        // Your own commands work with or without the name.
        return words.command(for: Command.request(in: said) ?? said) ?? Command.parse(said)
    }

    /// Returns false if it couldn't be done, after saying why.
    private func perform(_ command: Command, in target: NSRunningApplication?) async -> Bool {
        switch command {
        case .notes: onOpen(nil)
        case .dashboard: onOpen(.home)
        case .briefing(let home):
            await speak(await assistant.today().briefing(home: home))
            return true
        case .ask(let question):
            await speak(await assistant.reply(to: question))
            return true
        case .rewrite(let request):
            guard let selected = await Paster.selection() else { show("Select some text first", for: 2.5); return false }
            do {
                let text = try await Rewriter.rewrite(selected, request: request)
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target?.processIdentifier else {
                    Paster.copy(text)
                    show("You switched apps. Text copied", for: 3)
                    return true
                }
                Paster.paste(text)
            } catch Rewriter.Problem.unavailable {
                show("Needs Apple Intelligence", for: 3)
                return false
            } catch {
                show("Couldn’t rewrite that", for: 2.5)
                return false
            }
        default:
            if let problem = await CommandRunner.run(command, target: target) { show(problem, for: 2.5); return false }
        }
        model.phase = .pasted
        close(after: 0.9)
        return true
    }

    /// Says it, with the words appearing as they're spoken.
    private func speak(_ text: String) async {
        mode = .answering
        model.forgetWords()
        model.track.reset()
        // The voice doesn't share its loudness, so the bars follow a gentle speech-like rhythm.
        model.track.source = {
            let t = Date.now.timeIntervalSinceReferenceDate
            return 0.28 + 0.3 * abs(sin(t * 5.3)) * abs(sin(t * 1.9)) + .random(in: 0...0.22)
        }
        model.phase = .answering
        await assistant.say(text) { [model] in model.showLive($0) }
        mode = .idle
        close(after: 0.8)
    }

    private func record(_ text: String, samples: [Float], appID: String?) {
        try? StatsLog.add(DictationRecord(date: .now, words: StatsLog.wordCount(text),
                                          seconds: Double(samples.count) / Recorder.sampleRate, appID: appID))
        onFinished()
    }

    private func show(_ message: String, for seconds: Double) {
        model.phase = .message(message)
        close(after: seconds)
    }

    private func close(after seconds: Double) {
        let current = session
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard session == current else { return }
            model.phase = .hidden
            try? await Task.sleep(for: .milliseconds(600))
            guard session == current else { return }
            panel.dismiss()
            model.forgetWords()
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            activity = nil
        }
    }
}
