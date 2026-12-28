import AppKit
import AVFoundation
import FluidAudio

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = PanelModel()
    private let transcriber = Transcriber()
    private let keys = KeyListener()
    private let store = StatsStore()
    private let setup = Setup()
    private let history = History()
    private lazy var panel = NotchPanel(model: model)
    private lazy var dictation = Dictation(model: model, panel: panel, transcriber: transcriber, history: history)
    private lazy var dashboard = DashboardWindow(store: store, setup: setup, history: history)
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Murmur")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        keys.mode = { [unowned self] in dictation.mode }
        keys.onAction = { [unowned self] in dictation.handle($0) }
        dictation.onModeChange = { [unowned self] in keys.modeChanged() }
        dictation.onFinished = { [unowned self] in Task { await self.store.reload() } }

        panel.warmUp()
        setup.refresh(keysRunning: false)
        if !CommandLine.arguments.contains("--quiet") { dashboard.show() }

        Task {
            do { try await transcriber.prepare() } catch {
                NSLog("Murmur: model failed to load: \(error)")
                setup.modelFailed = true
            }
        }
        Task {
            if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
            }
            if !AXIsProcessTrusted() {
                AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            }
            // Starts by itself as soon as each permission is switched on.
            while true {
                if AXIsProcessTrusted() { _ = keys.start() }
                setup.refresh(keysRunning: keys.isRunning)
                if setup.microphone, setup.accessibility {
                    NSLog("Murmur: ready, confined: \(Confinement.active)")
                    break
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        dashboard.show()
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        setup.refresh(keysRunning: keys.isRunning)
        menu.addItem(withTitle: setup.ready ? "Ready. Tap right Option to dictate" : "Setup isn’t finished",
                     action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open Dashboard", action: #selector(openDashboard), keyEquivalent: "").target = self
        if !history.entries.isEmpty {
            menu.addItem(withTitle: "Copy Last Dictation", action: #selector(copyLast), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Murmur", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func makeMainMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "About Murmur", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Murmur", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit Murmur", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimise", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        let main = NSMenu()
        for menu in [app, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }

    @objc private func openDashboard() { dashboard.show() }
    @objc private func copyLast() { if let last = history.entries.first { Paster.copy(last.text) } }
}

/// `Murmur --transcribe file.wav` prints the text, to check the model without the microphone.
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

Confinement.begin()

/// `Murmur --live file.wav` replays a recording as if it were being spoken, to time the live words.
func replayLive(_ path: String) async -> Int32 {
    do {
        let transcriber = Transcriber()
        try await transcriber.prepare()
        let samples = try AudioConverter().resampleAudioFile(URL(fileURLWithPath: path))
        let reuse = BatchWindowReuseContext()
        var slowest = 0.0, total = 0.0, looks = 0
        for end in stride(from: 9_600, to: samples.count, by: 8_000) {
            let start = Date()
            let text = try await transcriber.transcribe(Array(samples[..<end]), reuse: reuse)
            let took = Date().timeIntervalSince(start)
            slowest = max(slowest, took); total += took; looks += 1
            if looks % 6 == 1 { print(String(format: "%5.1fs in, %.3fs | …%@", Double(end) / 16_000, took, String(text.suffix(60)))) }
        }
        let start = Date()
        let live = try await transcriber.transcribe(samples, reuse: reuse)
        let final = Date().timeIntervalSince(start)
        let plain = try await transcriber.transcribe(samples)
        print(String(format: "%.0fs of speech: average look %.3fs, slowest %.3fs, final %.3fs, same as a normal pass: %@",
                     Double(samples.count) / 16_000, total / Double(max(looks, 1)), slowest, final, live == plain ? "yes" : "NO"))
        return 0
    } catch {
        print("failed: \(error)")
        return 1
    }
}

let arguments = CommandLine.arguments
if arguments.contains("--check-access") {
    Confinement.report()
    exit(0)
}
if arguments.count > 2, arguments[1] == "--transcribe" {
    Task.detached { exit(await transcribeFiles(Array(arguments.dropFirst(2)))) }
    dispatchMain()
}

if arguments.count > 2, arguments[1] == "--live" {
    Task.detached { exit(await replayLive(arguments[2])) }
    dispatchMain()
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    if arguments.count > 2, arguments[1] == "--dashboard-picture" {
        app.setActivationPolicy(.accessory)
        Task { await Demo.pictureDashboard(to: arguments[2]); exit(0) }
        app.run()
    }
    if arguments.contains("--demo") {
        app.setActivationPolicy(arguments.contains("--regular") ? .regular : .accessory)
        Task { await Demo().run(); exit(0) }
        app.run()
    }
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
