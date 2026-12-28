import FluidAudio
import AppKit
import QuartzCore
import SwiftUI

/// `Murmur --demo` plays the notch invisibly with made-up sound and reports dropped frames.
@MainActor
final class Demo: NSObject {
    private let model = PanelModel()
    private lazy var panel = NotchPanel(model: model)
    private static let words = "Hey, can you make the button blue and move it to the top right, then show me a picture before you do anything else, because I want to check it looks right first.".split(separator: " ")
    private var speech: Transcriber?
    private var times: [CFTimeInterval] = []
    private var refresh = 1.0 / 60

    func run() async {
        let behind = CommandLine.arguments.contains("--behind")
        if CommandLine.arguments.contains("--speech") {
            speech = Transcriber()
            _ = try? await speech?.prepare()
        }
        panel.warmUp()
        panel.hideForTesting(behind: behind)
        try? await Task.sleep(for: .milliseconds(1200))
        if CommandLine.arguments.contains("--after-dashboard") {
            NSApp.setActivationPolicy(.regular)
            try? await Task.sleep(for: .milliseconds(800))
            NSApp.setActivationPolicy(.accessory)
            try? await Task.sleep(for: .milliseconds(800))
        }
        panel.present()
        print("  on screen: \(panel.isOnScreen), window \(panel.windowNumber)")
        fflush(stdout)
        let cpu = clock()
        // Optional real load: `--speech file.wav` runs speech recognition alongside.
        let arguments = CommandLine.arguments
        if let i = arguments.firstIndex(of: "--speech"), let speech {
            Task.detached {
                guard let samples = try? AudioConverter().resampleAudioFile(URL(fileURLWithPath: arguments[i + 1])) else { return }
                let reuse = BatchWindowReuseContext()
                for end in stride(from: 9_600, to: samples.count, by: 8_000) {
                    _ = try? await speech.transcribe(Array(samples[..<end]), reuse: reuse)
                    try? await Task.sleep(for: .milliseconds(350))
                }
            }
        }
        try? await Task.sleep(for: .milliseconds(200))
        let link = panel.contentView?.displayLink(target: self, selector: #selector(frame))
        // The meters cost more than the panel does, so `--unmetered` gives the true processor use.
        let metered = !CommandLine.arguments.contains("--unmetered")
        if metered { link?.add(to: .main, forMode: .common) }
        // Tells a blocked main thread apart from a screen that skipped a refresh.
        let watch = Task.detached { () -> [String] in
            var stalls: [String] = []
            let start = Date()
            while metered, !Task.isCancelled {
                let asked = Date()
                await MainActor.run {}
                let wait = Date().timeIntervalSince(asked)
                if wait > 0.012 { stalls.append(String(format: "%.2fs: %.0f ms", asked.timeIntervalSince(start), wait * 1000)) }
                try? await Task.sleep(for: .milliseconds(4))
            }
            return stalls
        }
        let begun = Date()
        model.track.source = {
            let t = Date().timeIntervalSince(begun)
            return 0.05 + max(0, sin(t * 2.1) + 0.6) * CGFloat.random(in: 0.2...0.6)
        }
        model.begin(for: NSWorkspace.shared.frontmostApplication)
        while Date().timeIntervalSince(begun) < 5 {
            model.tick(since: begun)
            let said = Int(Date().timeIntervalSince(begun) / 0.45) * 2
            if said > 2 { model.showLive(Self.words.prefix(said).joined(separator: " ")) }
            try? await Task.sleep(for: .milliseconds(100))
        }
        print(String(format: "  while listening: %.1f%% of one core", Double(clock() - cpu) / Double(CLOCKS_PER_SEC) / Date().timeIntervalSince(begun) * 100))
        for (phase, wait) in [(PanelPhase.transcribing, 500), (.sent, 900), (.message("Didn’t catch that"), 900), (.hidden, 600)] {
            model.phase = phase
            try? await Task.sleep(for: .milliseconds(wait))
        }
        link?.invalidate()
        watch.cancel()
        print("  main thread waits:", await watch.value.joined(separator: ", "))
        let gaps = zip(times.dropFirst(), times).map { $0 - $1 }
        let late = gaps.filter { $0 > refresh * 1.5 }
        for (i, gap) in gaps.enumerated() where gap > refresh * 1.5 {
            print(String(format: "  late at %.2fs: %.1f ms", times[i] - times[0], gap * 1000))
        }
        print(String(format: "  processor use: %.0f%% of one core", Double(clock() - cpu) / Double(CLOCKS_PER_SEC) / Date().timeIntervalSince(begun) * 100))
        print(String(format: "%d frames at %.0f Hz, %d late, longest gap %.1f ms",
                     gaps.count, 1 / refresh, late.count, (gaps.max() ?? 0) * 1000))
    }

    @objc private func frame(_ link: CADisplayLink) {
        refresh = link.duration
        times.append(CACurrentMediaTime())
    }

    /// `Murmur --dashboard-picture file.png` draws the dashboard, with sample numbers and words, without opening it.
    static func pictureDashboard(to path: String) async {
        let store = StatsStore(), setup = Setup(), history = History()
        setup.microphone = true
        setup.accessibility = true
        let calendar = Calendar.current
        var days: [String: DayTotal] = [:]
        for (ago, words) in [1240, 2100, 860, 3050, 1720, 420, 2600, 1980, 640, 1130, 2890, 3400, 1510, 300, 2240, 1875,
                             960, 0, 1420, 2050, 780, 1660, 2310, 540, 1190, 890, 1340, 260, 700, 450].enumerated() {
            let date = calendar.date(byAdding: .day, value: -ago, to: .now)!
            days[StatsSummary.key(date)] = DayTotal(words: words, dictations: words / 40, seconds: Double(words) / 142 * 60, apps: [
                "com.apple.Notes": words * 4 / 10, "com.apple.mail": words * 3 / 10,
                "com.apple.MobileSMS": words * 2 / 10, "com.apple.Safari": words / 10])
        }
        store.show(StatsSummary(days: days, today: .now))
        for (i, text) in ["Can you check the chart and tell me if the numbers look right?", "Yes, do it.",
                          "Move the button to the top right, make it blue, then show me a picture before you change anything else on that page.",
                          "Sounds good, thanks.", "One more thing."].enumerated().reversed() {
            history.add(text, appID: i == 3 ? "com.apple.MobileSMS" : i == 1 ? "com.apple.mail" : "com.apple.Notes", appName: nil,
                        at: .now.addingTimeInterval(Double(-i) * 170))
        }
        let host = NSHostingView(rootView: DashboardView(store: store, setup: setup, history: history))
        host.frame = NSRect(x: 0, y: 0, width: 920, height: 1200)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.appearance = NSAppearance(named: .darkAqua)
        try? await Task.sleep(for: .milliseconds(800))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
