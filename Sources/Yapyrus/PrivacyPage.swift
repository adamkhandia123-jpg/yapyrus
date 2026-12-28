import AppKit
import SwiftUI

/// Runs the real checks in front of you, and points at the code that does it.
struct PrivacyPage: View {
    @State private var checks: [Confinement.Check] = []
    @State private var shown = 0
    @State private var run = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.room) private var room

    private static let commit = Bundle.main.object(forInfoDictionaryKey: "YapyrusCommit") as? String

    private static let files = [
        ("Confinement.swift", "The lock. macOS enforces it from the moment Yapyrus opens until it quits."),
        ("KeyListener.swift", "Which keys Yapyrus can see, and when."),
        ("Recorder.swift", "The microphone. Sound stays in memory and is never written to a file."),
        ("Wake.swift", "Listening to be woken, if you switch it on."),
        ("History.swift", "Your words, deleted after 20 minutes."),
        ("StatsLog.swift", "Everything that is saved about a dictation: the date, length, word count and app."),
        ("Rewriter.swift", "The only code that uses a network, and only to reach AI apps on this Mac."),
    ]

    var body: some View {
        VStack(spacing: 12) {
            PageTitle(title: "Don’t take our word for it", detail: "Yapyrus tries to get at your private things right now, so you can watch macOS refuse.")
            HStack(alignment: .top, spacing: 12) {
                Tile(title: "Live check") {
                    VStack(spacing: 0) {
                        ForEach(Array(checks.enumerated()), id: \.element.id) { index, check in
                            let done = index < shown
                            HStack(spacing: 10) {
                                Image(systemName: !done ? "circle.dotted" : check.blocked ? "lock.fill" : "lock.open.fill")
                                    .font(.system(size: 12, weight: .semibold)).frame(width: 18)
                                    .foregroundStyle(done && !check.blocked ? Theme.red : .white)
                                    .contentTransition(.symbolEffect(.replace))
                                Text(check.name).font(.system(size: 14))
                                Spacer()
                                Text(!done ? "Trying…" : check.blocked ? "Blocked" : "Not blocked").font(.system(size: 13)).foregroundStyle(Theme.quiet)
                            }
                            .padding(.vertical, room.isWide ? 12 * room.scale : 7)
                            .opacity(done ? 1 : 0.4)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    Spacer(minLength: 0)
                    Button("Check again") { run += 1 }.buttonStyle(PillButton())
                }
                VStack(spacing: 12) {
                    Tile(title: "Blocked", style: checks.allSatisfy(\.blocked) ? .paper : .red) {
                        let blocked = checks.prefix(shown).filter(\.blocked).count
                        HStack(alignment: .bottom, spacing: 10) {
                            DotNumber(value: Double(blocked), dot: 9 * room.scale, gap: 3 * room.scale, color: checks.allSatisfy(\.blocked) ? TileStyle.paper.ink : .white)
                            Text("of \(checks.count)").font(.system(size: 20, weight: .light))
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(height: 150 * room.scale)
                    Tile(title: "What it is allowed") {
                        allowed("Microphone", Wake.onClaps || Wake.onWords ? "On, because you chose to wake it by sound. It’s checked on this Mac and thrown away, and it rests when your Mac is locked." : "Only while you’re dictating.")
                        if UserDefaults.standard.bool(forKey: Assistant.calendarSetting) { allowed("Calendar and reminders", "Read for your spoken update.") }
                        allowed("Accessibility", "To notice Option and Enter, find your cursor, and paste.")
                        allowed("A file you pick", "Only that one, by a helper that then quits.")
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: 330)
                if room.isWide { code }
            }
            .frame(minHeight: room.isWide ? room.size.height - 290 : nil)
            .fixedSize(horizontal: false, vertical: true)
            if !room.isWide { code }
        }
        .task(id: run) {
            shown = 0
            checks = Confinement.checks()
            for index in checks.indices {
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(index == 0 ? 500 : 130)) }
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { shown = index + 1 }
            }
        }
    }

    private var code: some View {
            Tile(title: "Read the code") {
                VStack(spacing: 0) {
                    ForEach(Self.files, id: \.0) { file, what in
                        Button { open("\(Self.tree)/Sources/Yapyrus/\(file)") } label: {
                            HStack(spacing: 14) {
                                Text(file).font(.system(size: 13, weight: .medium, design: .monospaced)).frame(width: 170, alignment: .leading)
                                Caption(what)
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.up.right").font(.system(size: 11)).foregroundStyle(Theme.quiet)
                            }
                            .padding(.vertical, room.isWide ? 15 * room.scale : 8).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 12) {
                    Button("Open on GitHub") { open(Self.tree) }.buttonStyle(PillButton(prominent: true))
                    if let commit = Self.commit { Caption("These links show the exact code this copy was built from: \(commit.prefix(7)).") }
                }
            }
    }

    private static var tree: String { "\(Project.page)/blob/\(commit ?? "main")" }

    private func open(_ address: String) {
        NSWorkspace.shared.open(URL(string: address.hasSuffix(".swift") ? address : address.replacingOccurrences(of: "/blob/", with: "/tree/"))!)
    }

    private func allowed(_ name: String, _ why: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.system(size: 14, weight: .medium))
            Caption(why)
        }
    }
}
