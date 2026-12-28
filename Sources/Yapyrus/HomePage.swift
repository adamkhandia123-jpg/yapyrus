import SwiftUI

struct HomePage: View {
    let store: StatsStore
    let setup: Setup
    let clash: KeyClash
    @AppStorage(TalkKey.setting) private var key = TalkKey.rightOption
    let history: History
    let active: Bool
    let openings: Int
    let openNotes: () -> Void

    @Environment(\.room) private var room

    private var summary: StatsSummary { store.summary }
    private var k: CGFloat { room.scale }
    /// What's left of a tall window for the last row.
    private var rest: CGFloat { max(0, room.size.height - 140 - 510 * k - 24 - 52) }

    var body: some View {
        VStack(spacing: 12) {
            if !setup.ready { SetupCard(setup: setup).transition(.opacity) }
            if let app = clash.culprit {
                Tile(title: "Something else is using your key", style: .red) { ClashAdvice(app: app) }.transition(.scale(scale: 0.95).combined(with: .opacity))
            }
            HStack(spacing: 12) {
                hero.entrance(0)
                Speedometer(speed: Double(summary.wordsPerMinute), openings: openings).frame(width: 260 * k, height: 260 * k).entrance(1)
            }
            .frame(height: 260 * k)
            HStack(spacing: 12) {
                Tile(title: "Last 30 days") { DotChart(days: summary.lastDays) }.entrance(2)
                Tile(title: "Streak", style: .red) { Streak(summary: summary) }.frame(width: 176 * k).entrance(3)
                Tile(title: "Time saved", style: .paper) { TimeSaved(seconds: summary.secondsSaved) }.frame(width: 176 * k).entrance(4)
            }
            .frame(height: 250 * k)
            HStack(spacing: 12) {
                Tile(title: "Top apps") { TopApps(apps: summary.topApps) }.entrance(5)
                Tile(title: "Last 20 minutes") { HistoryList(history: history) }.entrance(6)
            }
            .frame(minHeight: rest)
            .fixedSize(horizontal: false, vertical: true)
            Label(Confinement.active ? "Yapyrus is blocked from your photos, the internet and any file you don’t pick. See for yourself in Privacy."
                                     : "Yapyrus couldn’t block its access to files. Quit and reopen it.",
                  systemImage: Confinement.active ? "lock.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12)).foregroundStyle(Theme.quiet).padding(.top, 8)
        }
        .animation(.smooth(duration: 1.1), value: summary)
        .animation(.smooth(duration: 0.35), value: setup.ready)
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: clash.culprit)
        .animation(.smooth(duration: 0.25), value: history.entries)
    }

    private var hero: some View {
        ZStack(alignment: .topLeading) {
            DotSky(active: active)
            VStack(alignment: .leading, spacing: 0) {
                Text("WORDS DICTATED").font(.system(size: 11 * min(k, 1.25), weight: .medium, design: .monospaced)).foregroundStyle(.white.opacity(0.85))
                DotNumber(value: Double(summary.words), dot: 8.4 * k, gap: 2.8 * k).padding(.top, 18 * k)
                Text("\((summary.lastDays.last?.words ?? 0).formatted()) today, \(summary.wordsThisWeek.formatted()) this week")
                    .font(.system(size: 15 * k, weight: .medium)).monospacedDigit().padding(.top, 14 * k)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button("Open notes", action: openNotes).buttonStyle(PillButton(prominent: true))
                    if setup.ready {
                        Text("Tap \(key.name) to talk, twice for a note").font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(.black.opacity(0.45), in: .capsule)
                    }
                }
            }
            .padding(20 * k)
        }
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
    }
}

/// Sweeps up from zero, a little past your speed and back, whenever the window opens.
private struct Speedometer: View {
    let speed: Double
    let openings: Int
    @State private var needle = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Dial(speed: needle)
            .onChange(of: openings, initial: true) { sweep() }
            .onChange(of: speed) { sweep(from: needle) }
    }

    private func sweep(from start: Double = 0) {
        guard !reduceMotion else { needle = speed; return }
        var instantly = Transaction()
        instantly.disablesAnimations = true
        withTransaction(instantly) { needle = start }
        // A moment later, so it starts from zero once the window is on screen.
        Task {
            try? await Task.sleep(for: .milliseconds(start == 0 ? 250 : 0))
            withAnimation(.spring(response: 1.15, dampingFraction: 0.6)) { needle = speed }
        }
    }
}

/// Speaking speed on a round dial, from 0 to 200 words a minute.
private struct Dial: View, Animatable {
    var speed: Double
    @Environment(\.room) private var room
    var animatableData: Double {
        get { speed }
        set { speed = newValue }
    }

    var body: some View {
        let k = room.scale
        ZStack {
            Circle().fill(Theme.tile)
            Canvas { canvas, size in
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                let ticks = 61
                let reached = min(1, max(0, speed / 200)) * Double(ticks - 1)
                for i in 0..<ticks {
                    let angle = Angle.degrees(135 + 270 * Double(i) / Double(ticks - 1)).radians
                    let long = i.isMultiple(of: 15)
                    let outer = size.width / 2 - 16 * k, inner = outer - (long ? 18 : 11) * k
                    var line = Path()
                    line.move(to: CGPoint(x: centre.x + cos(angle) * inner, y: centre.y + sin(angle) * inner))
                    line.addLine(to: CGPoint(x: centre.x + cos(angle) * outer, y: centre.y + sin(angle) * outer))
                    canvas.stroke(line, with: .color(.white.opacity(Double(i) <= reached ? 1 : 0.18)), style: StrokeStyle(lineWidth: 2.5 * k, lineCap: .round))
                }
                let angle = Angle.degrees(135 + 270 * min(1, max(0, speed / 200))).radians
                let reach = size.width / 2 - 46 * k
                let tip = CGPoint(x: centre.x + cos(angle) * reach, y: centre.y + sin(angle) * reach)
                canvas.fill(Circle().path(in: CGRect(x: tip.x - 6 * k, y: tip.y - 6 * k, width: 12 * k, height: 12 * k)), with: .color(Theme.red))
            }
            VStack(spacing: 10) {
                DotNumber(value: max(0, speed), dot: 5.4 * k, gap: 1.8 * k)
                Text("words a minute").font(.system(size: 12 * k)).foregroundStyle(Theme.quiet)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Speaking speed, \(Int(speed)) words a minute")
    }
}

/// Each day is a column of dots. They fill in from left to right, and today is red.
private struct DotChart: View {
    let days: [StatsSummary.Day]
    @State private var hovered: Date?
    @State private var progress = 0.0
    @Environment(\.room) private var room

    var body: some View {
        let shown = days.first { $0.date == hovered } ?? days.last
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let shown {
                    Text(shown.words.formatted()).font(.system(size: 22 * room.scale, weight: .light)).monospacedDigit().contentTransition(.numericText())
                    Text(shown.date == days.last?.date ? "words today" : "words on \(shown.date.formatted(.dateTime.weekday(.wide).day().month()))")
                        .font(.system(size: 13)).foregroundStyle(Theme.quiet)
                }
            }
            .animation(.smooth(duration: 0.2), value: hovered)
            DotColumns(days: days, hovered: hovered, progress: progress)
                .overlay {
                    GeometryReader { geo in
                        Color.clear.contentShape(.rect).onContinuousHover { phase in
                            guard case .active(let point) = phase, !days.isEmpty else { hovered = nil; return }
                            let index = Int(point.x / (geo.size.width / CGFloat(days.count)))
                            let day = days.indices.contains(index) ? days[index].date : nil
                            if day != hovered { hovered = day }
                        }
                    }
                }
        }
        .onChange(of: days.isEmpty, initial: true) {
            if !days.isEmpty { withAnimation(.easeOut(duration: 1.1).delay(0.25)) { progress = 1 } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Words a day for the last 30 days. Best day \((days.map(\.words).max() ?? 0).formatted()) words. Today \((days.last?.words ?? 0).formatted()).")
    }
}

private struct DotColumns: View, Animatable {
    let days: [StatsSummary.Day]
    let hovered: Date?
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { canvas, size in
            let rows = 10
            let most = Double(max(days.map(\.words).max() ?? 0, 1))
            let width = size.width / CGFloat(max(days.count, 1)), pitch = size.height / CGFloat(rows)
            let dot = min(pitch, width) * 0.72
            for (x, day) in days.enumerated() {
                let arrived = min(1, max(0, progress * 1.7 - 0.7 * Double(x) / Double(days.count)))
                let height = day.words == 0 ? 0 : max(1, Double(day.words) / most * Double(rows))
                let filled = (height * arrived).rounded()
                let color: Color = day.date == days.last?.date ? Theme.red : .white
                let dim = hovered != nil && hovered != day.date
                for row in 0..<rows {
                    let spot = CGRect(x: (CGFloat(x) + 0.5) * width - dot / 2, y: size.height - (CGFloat(row) + 0.5) * pitch - dot / 2, width: dot, height: dot)
                    canvas.fill(Circle().path(in: spot), with: .color(Double(row) < filled ? color.opacity(dim ? 0.4 : 1) : .white.opacity(0.07)))
                }
            }
        }
    }
}

private struct TimeSaved: View {
    let seconds: Double
    @Environment(\.room) private var room

    var body: some View {
        let k = room.scale
        let minutes = Int(seconds / 60)
        let ink = TileStyle.paper.ink
        HStack(alignment: .bottom, spacing: 6) {
            DotNumber(value: Double(minutes / 60), dot: 6.4 * k, gap: 2.1 * k, color: ink)
            Text("h").font(.system(size: 20 * k, weight: .light))
        }
        HStack(alignment: .bottom, spacing: 6) {
            DotNumber(value: Double(minutes % 60), dot: 6.4 * k, gap: 2.1 * k, color: ink)
            Text("m").font(.system(size: 20 * k, weight: .light))
        }
        Spacer(minLength: 0)
        Text("against typing at 40 words a minute").font(.system(size: 11 * min(k, 1.3))).foregroundStyle(TileStyle.paper.quiet)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Streak: View {
    let summary: StatsSummary
    @Environment(\.room) private var room

    var body: some View {
        let k = room.scale
        DotNumber(value: Double(summary.streak), dot: 9 * k, gap: 3 * k)
        Text(summary.streak == 1 ? "day in a row" : "days in a row").font(.system(size: 14 * k, weight: .medium))
        Spacer(minLength: 0)
        HStack(spacing: 0) {
            ForEach(summary.lastDays.suffix(7)) { day in
                VStack(spacing: 5) {
                    Circle().fill(.white.opacity(day.words == 0 ? 0.28 : 1)).frame(width: 10 * k, height: 10 * k)
                    Text(day.date.formatted(.dateTime.weekday(.narrow))).font(.system(size: 10, design: .monospaced))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct SetupCard: View {
    let setup: Setup

    var body: some View {
        Tile(title: "Finish setting up") {
            if setup.modelFailed { Caption("The speech model didn’t load. Run install.sh again.") }
            row("Microphone", "So Yapyrus can hear you", done: setup.microphone, action: setup.openMicrophone)
            row("Accessibility", "So it can notice Option and Enter, and paste for you",
                done: setup.accessibility, action: setup.openAccessibility)
        }
    }

    private func row(_ name: String, _ why: String, done: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? .white : Theme.red)
            Text(name).fontWeight(.medium)
            Caption(why)
            Spacer()
            if done { Caption("On") } else { Button("Allow…", action: action).buttonStyle(PillButton(prominent: true)) }
        }
    }
}

private struct TopApps: View {
    let apps: [StatsSummary.App]
    @Environment(\.room) private var room

    var body: some View {
        if apps.isEmpty { Caption("Apps you dictate into will appear here.") }
        VStack(spacing: 0) {
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                let info = AppInfo.find(app.id)
                if index > 0 { Rectangle().fill(.white.opacity(0.1)).frame(height: 1) }
                HStack(spacing: 10) {
                    Image(nsImage: info.icon).resizable().frame(width: 24, height: 24)
                    Text(info.name).font(.system(size: 14, weight: .medium)).lineLimit(1).frame(width: room.isWide ? 130 : 84, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.1))
                            Capsule().fill(index == 0 ? Theme.red : .white).frame(width: max(5, geo.size.width * app.share))
                        }
                    }
                    .frame(height: 5)
                    Text(app.words.formatted()).font(.system(size: 14)).monospacedDigit().frame(width: 58, alignment: .trailing)
                }
                .padding(.vertical, 10 * room.scale)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(info.name), \(app.words.formatted()) words")
            }
        }
    }
}

private struct HistoryList: View {
    let history: History
    @State private var showAll = false
    @Environment(\.room) private var room
    @State private var copied: UUID?
    private var few: Int { room.scale > 1.15 ? 5 : 3 }

    var body: some View {
        if history.entries.isEmpty { Text("Nothing here right now.").font(.system(size: 14)) }
        ForEach(showAll ? history.entries : Array(history.entries.prefix(few))) { entry in
            HStack(alignment: .top, spacing: 10) {
                Image(nsImage: AppInfo.find(entry.appID ?? "").icon).resizable().frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.text).font(.system(size: 14)).lineLimit(2).textSelection(.enabled)
                    Text(entry.date, style: .time).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.quiet)
                }
                Spacer(minLength: 8)
                Button(copied == entry.id ? "Copied" : "Copy") {
                    Paster.copy(entry.text)
                    copied = entry.id
                }
                .buttonStyle(PillButton())
            }
            .contextMenu { Button("Delete") { history.remove(entry) } }
            .transition(.opacity)
        }
        if !history.entries.isEmpty {
            HStack {
                if history.entries.count > few {
                    Button(showAll ? "Show fewer" : "Show all \(history.entries.count)") { showAll.toggle() }
                }
                Spacer()
                Button("Delete all now") { history.clear() }
            }
            .buttonStyle(PillButton())
        }
        Spacer(minLength: 0)
        Caption("Your words are deleted after 20 minutes. Audio is never saved.")
    }
}

/// App names and icons, looked up once each.
@MainActor
enum AppInfo {
    private static var known: [String: (name: String, icon: NSImage)] = [:]

    static func find(_ id: String) -> (name: String, icon: NSImage) {
        if let hit = known[id] { return hit }
        let result: (String, NSImage)
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            let name = FileManager.default.displayName(atPath: url.path)
            result = (name.hasSuffix(".app") ? String(name.dropLast(4)) : name, NSWorkspace.shared.icon(forFile: url.path))
        } else {
            result = (id.contains("WebApp") ? "Web app" : "Other app", NSWorkspace.shared.icon(for: .applicationBundle))
        }
        known[id] = result
        return result
    }
}
