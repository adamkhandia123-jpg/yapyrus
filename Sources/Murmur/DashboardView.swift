import SwiftUI

struct DashboardView: View {
    let store: StatsStore
    let setup: Setup
    let history: History
    let openNotes: () -> Void

    private var summary: StatsSummary { store.summary }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 30) // the window buttons' own strip, so nothing scrolls under them
            ScrollView {
                VStack(spacing: 14) {
                    hero
                    if !setup.ready { SetupCard(setup: setup).transition(.opacity) }
                    Card(title: "Last 30 days", symbol: "calendar") { DotChart(days: summary.lastDays) }
                    HStack(spacing: 14) {
                        Card(title: "Time saved", symbol: "clock") { TimeSaved(seconds: summary.secondsSaved) }
                        Card(title: "Speaking speed", symbol: "gauge.with.needle") { Speed(wordsPerMinute: summary.wordsPerMinute) }
                        Card(title: "Streak", symbol: "flame") { Streak(summary: summary) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top, spacing: 14) {
                        Card(title: "Top apps", symbol: "square.grid.2x2") { TopApps(apps: summary.topApps) }
                        Card(title: "Last 20 minutes", symbol: "text.quote") { HistoryList(history: history) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Card(title: "Tidy-up", symbol: "wand.and.sparkles") { TidyUpSwitch() }
                    footer
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
                .animation(.smooth(duration: 0.35), value: summary)
                .animation(.smooth(duration: 0.35), value: setup.ready)
                .animation(.smooth(duration: 0.25), value: history.entries)
            }
            .scrollIndicators(.never)
        }
        .ignoresSafeArea(edges: .top)
        .foregroundStyle(.white)
        .frame(minWidth: 820, minHeight: 560)
        .background { Sky() }
        .environment(\.colorScheme, .dark)
    }

    private var hero: some View {
        VStack(spacing: 12) {
            Text("Words dictated").font(.system(size: 22, weight: .regular))
            DotText(text: summary.words.formatted(.number.locale(Locale(identifier: "en_GB"))), dot: 9, gap: 3)
            Text("Today \((summary.lastDays.last?.words ?? 0).formatted())   ·   This week \(summary.wordsThisWeek.formatted())")
                .font(.system(size: 15, weight: .medium)).monospacedDigit()
            if setup.ready {
                HStack(spacing: 7) {
                    Circle().fill(Theme.red).frame(width: 7, height: 7)
                    Text("Tap right Option to dictate, or double-tap for a note").font(.system(size: 12)).foregroundStyle(Theme.quiet)
                    Button("Open notes", action: openNotes).buttonStyle(PillButton()).padding(.leading, 6)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
        .padding(.bottom, 22)
    }

    private var footer: some View {
        Label(Confinement.active ? "Murmur is blocked from your files, photos and the internet."
                                 : "Murmur couldn’t block its access to files. Quit and reopen it.",
              systemImage: Confinement.active ? "lock.fill" : "exclamationmark.triangle.fill")
            .font(.system(size: 12)).foregroundStyle(Theme.quiet)
            .padding(.top, 6)
    }
}

private struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
    }
}

private struct DotChart: View {
    let days: [StatsSummary.Day]
    @State private var hovered: Date?
    private static let rows = 12

    var body: some View {
        let most = max(days.map(\.words).max() ?? 0, 1)
        let shown = days.first { $0.date == hovered } ?? days.last
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                if let shown {
                    Text(shown.date == days.last?.date ? "Today" : shown.date.formatted(.dateTime.weekday(.wide).day().month()))
                        .font(.system(size: 15, weight: .medium))
                    Text("\(shown.words.formatted()) words").font(.system(size: 15)).foregroundStyle(Theme.quiet).monospacedDigit()
                }
                Spacer()
                Text("Best day \((days.map(\.words).max() ?? 0).formatted())").font(.system(size: 12)).foregroundStyle(Theme.quiet).monospacedDigit()
            }
            GeometryReader { geo in
                let width = geo.size.width / CGFloat(max(days.count, 1))
                let pitch = geo.size.height / CGFloat(Self.rows)
                let dot = min(pitch, width) * 0.68
                Canvas { canvas, size in
                    for (x, day) in days.enumerated() {
                        let filled = day.words == 0 ? 0 : max(1, Int((Double(day.words) / Double(most) * Double(Self.rows)).rounded()))
                        let colour: Color = day.date == days.last?.date ? Theme.red : .white
                        for row in 0..<Self.rows {
                            let spot = CGRect(x: (CGFloat(x) + 0.5) * width - dot / 2,
                                              y: size.height - (CGFloat(row) + 0.5) * pitch - dot / 2, width: dot, height: dot)
                            let dim = hovered != nil && hovered != day.date
                            canvas.fill(Circle().path(in: spot),
                                        with: .color(row < filled ? colour.opacity(dim ? 0.45 : 1) : .white.opacity(0.1)))
                        }
                    }
                }
                .contentShape(.rect)
                .onContinuousHover { phase in
                    guard case .active(let point) = phase else { hovered = nil; return }
                    let index = Int(point.x / width)
                    let day = days.indices.contains(index) ? days[index].date : nil
                    if day != hovered { hovered = day }
                }
            }
            .frame(height: 150)
            HStack {
                if let first = days.first { Text(first.date.formatted(.dateTime.day().month())) }
                Spacer()
                Text("Today")
            }
            .font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.quiet)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Words a day for the last 30 days. Best day \(most.formatted()) words. Today \((days.last?.words ?? 0).formatted()).")
    }
}

private struct TimeSaved: View {
    let seconds: Double
    var body: some View {
        let minutes = Int(seconds / 60)
        DotText(text: minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m")
        Spacer(minLength: 0)
        Caption("Compared with typing at 40 words a minute.")
    }
}

private struct Speed: View {
    let wordsPerMinute: Int
    var body: some View {
        DotText(text: "\(wordsPerMinute)")
        Canvas { canvas, size in
            let count = 25
            let pitch = size.width / CGFloat(count)
            for i in 0..<count {
                let speed = Double(i) * 200 / Double(count - 1)
                let on = speed <= Double(wordsPerMinute)
                let last = on && speed + 200 / Double(count - 1) > Double(wordsPerMinute)
                canvas.fill(Circle().path(in: CGRect(x: CGFloat(i) * pitch, y: 0, width: 5, height: 5)),
                            with: .color(last ? Theme.red : .white.opacity(on ? 0.9 : 0.16)))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
        Spacer(minLength: 0)
        Caption("Words a minute. Most people type about 40.")
    }
}

private struct Streak: View {
    let summary: StatsSummary
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            DotText(text: "\(summary.streak)")
            Text(summary.streak == 1 ? "day" : "days").font(.system(size: 15, weight: .medium))
        }
        HStack(spacing: 0) {
            ForEach(summary.lastDays.suffix(7)) { day in
                let today = day.date == summary.lastDays.last?.date
                VStack(spacing: 5) {
                    Circle().fill(day.words == 0 ? Theme.faint : today ? Theme.red : .white).frame(width: 9, height: 9)
                    Text(day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.quiet)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
        Spacer(minLength: 0)
        Caption("Longest: \(summary.longestStreak) \(summary.longestStreak == 1 ? "day" : "days").")
    }
}

private struct SetupCard: View {
    let setup: Setup

    var body: some View {
        Card(title: "Finish setting up", symbol: "checklist") {
            if setup.modelFailed { Caption("The speech model didn’t load. Run install.sh again.") }
            row("Microphone", "So Murmur can hear you", done: setup.microphone, action: setup.openMicrophone)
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
            if done { Caption("On") } else { Button("Allow…", action: action).buttonStyle(PillButton()) }
        }
    }
}

private struct TopApps: View {
    let apps: [StatsSummary.App]

    var body: some View {
        if apps.isEmpty { Caption("Apps you dictate into will appear here.") }
        VStack(spacing: 0) {
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                let info = AppInfo.find(app.id)
                if index > 0 { Rectangle().fill(.white.opacity(0.1)).frame(height: 1) }
                HStack(spacing: 10) {
                    Image(nsImage: info.icon).resizable().frame(width: 24, height: 24)
                    Text(info.name).font(.system(size: 14, weight: .medium)).lineLimit(1).frame(width: 84, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.black.opacity(0.25))
                            Capsule().fill(.white).frame(width: max(5, geo.size.width * app.share))
                        }
                    }
                    .frame(height: 5)
                    Text(app.words.formatted()).font(.system(size: 14)).monospacedDigit().frame(width: 58, alignment: .trailing)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(info.name), \(app.words.formatted()) words")
            }
        }
    }
}

private struct TidyUpSwitch: View {
    @AppStorage(TidyUp.setting) private var isOn = true

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Take out ums, stumbles and corrections").font(.system(size: 14, weight: .medium))
                Caption("“Um, let’s meet at 2, actually 3” becomes “Let’s meet at 3”.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .tint(Theme.red)
    }
}

private struct HistoryList: View {
    let history: History
    @State private var showAll = false
    @State private var copied: UUID?

    var body: some View {
        if history.entries.isEmpty { Text("Nothing here right now.").font(.system(size: 14)) }
        ForEach(showAll ? history.entries : Array(history.entries.prefix(3))) { entry in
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
                if history.entries.count > 3 {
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
