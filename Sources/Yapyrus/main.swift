import AppKit
import AVFoundation
import FluidAudio

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = PanelModel()
    private let transcriber = Transcriber()
    private let ears = WakeListener()
    private var asleep = false
    private let clash = KeyClash()
    private lazy var assistant = Assistant(store: store, notes: notes)
    private let keys = KeyListener()
    private let store = StatsStore()
    private let setup = Setup()
    private let history = History()
    private let notes = Notes()
    private let words = Words()
    private let files = FileTranscriber()
    private let navigator = Navigator()
    private lazy var panel = NotchPanel(model: model)
    private lazy var dictation = Dictation(model: model, panel: panel, transcriber: transcriber, history: history, notes: notes, words: words, assistant: assistant)
    private lazy var window = MainWindow(store: store, navigator: navigator) { [unowned self] in
        MainView(navigator: navigator, store: store, setup: setup, clash: clash, history: history, words: words, files: files, notes: notes,
                 floatNotes: { [unowned self] in notesWindow.show() },
                 sayNote: { [unowned self] in dictation.startNote() },
                 modelChanged: { [unowned self] in loadModel() },
                 wakeChanged: { [unowned self] in listenToWake() },
                 brief: { [unowned self] in dictation.brief() })
    }
    private lazy var notesWindow = NotesWindow(notes: notes) { [unowned self] in dictation.startNote() }
    private var statusItem: NSStatusItem?

    private(set) static weak var current: AppDelegate?

    func wake() { dictation.startHandsFree() }
    func brief() { dictation.brief() }
    func note() { dictation.startNote() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard isOnlyCopy(), isInstalled() else { return }
        Self.current = self
        NSApp.mainMenu = makeMainMenu()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Yapyrus")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        keys.mode = { [unowned self] in dictation.mode }
        keys.onKeyDown = { [unowned self] in clash.keyDown() }
        keys.onAction = { [unowned self] action in
            if action == .toggle, dictation.mode == .idle { clash.pressed(.tap) }
            if action == .note { clash.pressed(.doubleTap) }
            dictation.handle(action)
        }
        dictation.onModeChange = { [unowned self] in
            keys.modeChanged()
            listenToWake()
        }
        ears.onClaps = { [unowned self] in dictation.startHandsFree() }
        ears.onSpeech = { [unowned self] in dictation.overheard($0) }
        restWhenLocked()
        dictation.onFinished = { [unowned self] in Task { await self.store.reload() } }

        panel.warmUp()
        dictation.onOpen = { [unowned self] page in
            if let page { open(page) } else { notesWindow.show() }
        }

        setup.refresh(keysRunning: false)
        if !CommandLine.arguments.contains("--quiet"), !openedAtLogin { window.show() }

        loadModel()
        listenToWake()
        Task {
            // The welcome asks for these itself, once it has explained them.
            while navigator.welcoming {
                watchKeys()
                try? await Task.sleep(for: .milliseconds(400))
            }
            if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
            }
            if !AXIsProcessTrusted() {
                AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            }
            // Starts by itself as soon as each permission is switched on, and notices if one is switched off.
            var wasReady = false
            while true {
                watchKeys()
                let ready = setup.microphone && setup.accessibility
                if ready, !wasReady {
                    NSLog("Yapyrus: ready, confined: \(Confinement.active)")
                    listenToWake()
                }
                wasReady = ready
                try? await Task.sleep(for: .seconds(ready ? 3 : 1), tolerance: .seconds(1))
            }
        }
    }

    private func watchKeys() {
        if AXIsProcessTrusted() { _ = keys.start() } else if keys.isRunning { keys.stop() }
        setup.refresh(keysRunning: keys.isRunning)
    }

    /// Two copies would both hear the key, and paste everything twice.
    private func isOnlyCopy() -> Bool {
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            // The helper that reads recordings has no windows, and doesn't count.
            .filter { $0 != .current && !$0.isTerminated && $0.activationPolicy != .prohibited }
        guard let other = others.first?.bundleURL else { return true }
        NSWorkspace.shared.openApplication(at: other, configuration: .init()) { _, _ in exit(0) }
        return false
    }

    /// Permissions given to a copy inside the download would be lost when it's ejected.
    private func isInstalled() -> Bool {
        guard InstallPlace.isTemporary(Bundle.main.bundlePath) else { return true }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Move Yapyrus to Applications first"
        alert.informativeText = "In the Yapyrus window, drag Yapyrus onto the Applications folder. Then open it from Applications."
        alert.addButton(withTitle: "OK")
        alert.runModal()
        NSApp.terminate(nil)
        return false
    }

    private var openedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    /// Off unless it's been switched on, and never while dictating, locked or with the display asleep.
    private func listenToWake() {
        let free = dictation.mode == .idle && !asleep && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        ears.listen(claps: free && Wake.onClaps, words: free && Wake.onWords)
    }

    private func restWhenLocked() {
        func watch(_ center: NotificationCenter, _ name: String, _ asleep: Bool) {
            center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.asleep = asleep
                    self?.listenToWake()
                }
            }
        }
        watch(DistributedNotificationCenter.default(), "com.apple.screenIsLocked", true)
        watch(DistributedNotificationCenter.default(), "com.apple.screenIsUnlocked", false)
        watch(NSWorkspace.shared.notificationCenter, NSWorkspace.screensDidSleepNotification.rawValue, true)
        watch(NSWorkspace.shared.notificationCenter, NSWorkspace.screensDidWakeNotification.rawValue, false)
    }

    private func loadModel() {
        Task {
            do {
                try await transcriber.prepare()
                setup.modelFailed = false
            } catch {
                NSLog("Yapyrus: model failed to load: \(error)")
                setup.modelFailed = true
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window.show()
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        setup.refresh(keysRunning: keys.isRunning)
        menu.addItem(withTitle: setup.ready ? "Ready. Tap \(TalkKey.chosen.name) to dictate" : "Setup isn’t finished",
                     action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open Yapyrus", action: #selector(openYapyrus), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Open Notes", action: #selector(openNotes), keyEquivalent: "").target = self
        if !history.entries.isEmpty {
            menu.addItem(withTitle: "Copy Last Dictation", action: #selector(copyLast), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Report a Problem…", action: #selector(reportProblem), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit Yapyrus", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func makeMainMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "About Yapyrus", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Yapyrus", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit Yapyrus", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimise", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        let main = NSMenu()
        for menu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }

    /// "Open With" in Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let file = urls.first(where: \.isFileURL) else { return }
        open(.files)
        files.start(file)
    }

    func applicationWillTerminate(_ notification: Notification) {
        notes.save()
        files.reset()
    }

    private func open(_ page: Page) {
        navigator.page = page
        window.show()
    }

    @objc private func reportProblem() { Project.reportProblem() }
    @objc private func openNotes() { notesWindow.show() }
    @objc private func openYapyrus() { window.show() }
    @objc private func copyLast() { if let last = history.entries.first { Paster.copy(last.text) } }
}

enum InstallPlace {
    /// Inside a disk image, or the hidden folder macOS runs a downloaded app from before it's been moved.
    static func isTemporary(_ path: String) -> Bool { path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/") }
}

enum Project {
    static let page = "https://github.com/adamkhandia123-jpg/yapyrus"
    /// Opens the form in your browser. Nothing is sent by Yapyrus.
    static func reportProblem() { NSWorkspace.shared.open(URL(string: page + "/issues/new/choose")!) }
}

/// `Yapyrus --transcribe file.wav` prints the text, to check the model without the microphone.
func transcribeFiles(_ paths: [String]) async -> Int32 {
    do {
        let transcriber = Transcriber()
        try await transcriber.prepare()
        for path in paths {
            let samples = try AudioConverter().resampleAudioFile(URL(fileURLWithPath: path))
            let start = Date()
            let text = try await transcriber.transcribe(samples)
            print(String(format: "%.2fs | %@", Date().timeIntervalSince(start), text))
        }
        return 0
    } catch {
        print("failed: \(error)")
        return 1
    }
}

if let job = FileJob.claim() {
    Confinement.begin(alsoReading: job.path)
    guard Confinement.active else { exit(1) }
    Task.detached { await job.run(); exit(0) }
    NSApplication.shared.setActivationPolicy(.prohibited)
    NSApplication.shared.run()
}

Confinement.begin()

let arguments = CommandLine.arguments
if arguments.contains("--check-access") {
    for check in Confinement.checks() { print(check.blocked ? "blocked" : "OPEN   ", check.name) }
    exit(0)
}
if arguments.count > 2, arguments[1] == "--transcribe" {
    Task.detached { exit(await transcribeFiles(Array(arguments.dropFirst(2)))) }
    dispatchMain()
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
