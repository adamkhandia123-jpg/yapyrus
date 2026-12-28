import AVFoundation
import EventKit
import Foundation
import IOKit.ps

/// What Yapyrus knows about your day. All of it comes from this Mac.
struct Today: Equatable {
    var now = Date.now
    var words = 0
    var topApp: String?
    var streak = 0
    var notes = 0
    var battery: Int?
    var charging = false
    /// Nil if the calendar isn't switched on.
    var events: [(title: String, start: Date)]?
    var reminders: [String]?

    static func == (a: Today, b: Today) -> Bool { a.now == b.now && a.words == b.words }

    /// The spoken update.
    func briefing(home: Bool, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: now)
        let greeting = home ? "Welcome home." : hour < 5 ? "You're up late." : hour < 12 ? "Good morning." : hour < 18 ? "Good afternoon." : "Good evening."
        var lines = [greeting, "It's \(time) on \(day)."]

        if let events {
            let left = events.filter { $0.start > now }.sorted { $0.start < $1.start }
            if let next = left.first {
                lines.append("\(count(left.count, "thing")) left in your calendar. Next is \(next.title), at \(Self.clock(next.start)).")
            } else { lines.append(events.isEmpty ? "Your calendar is clear today." : "Nothing else in your calendar today.") }
        }
        if let reminders, !reminders.isEmpty {
            lines.append("\(count(reminders.count, "reminder")) due: \(Self.list(Array(reminders.prefix(3))))\(reminders.count > 3 ? ", and more" : "").")
        }
        if words > 0 {
            lines.append("You've spoken \(words.formatted(.number.locale(Locale(identifier: "en_GB")))) words today\(topApp.map { ", mostly in \($0)" } ?? "").")
            if streak > 1 { lines.append("That's \(streak) days in a row.") }
        }
        if notes > 0 { lines.append("You saved \(count(notes, "note")).") }
        if let battery, !charging, battery <= 30 { lines.append("Your battery is at \(battery) percent, so you may want to plug in.") }
        return lines.joined(separator: " ")
    }

    /// Questions that don't need a model.
    func answer(_ question: String) -> String? {
        let asked = question.lowercased().filter { $0.isLetter || $0 == " " }
        if asked.contains("what time") || asked.contains("whats the time") || asked.contains("what is the time") { return "It's \(time)." }
        if asked.contains("what day") || asked.contains("the date") || asked.contains("whats today") { return "It's \(day)." }
        if asked.contains("battery") { return battery.map { "Your battery is at \($0) percent\(charging ? ", and charging" : "")." } ?? "This Mac doesn't have a battery." }
        return nil
    }

    private var time: String { Self.clock(now) }
    private var day: String { now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "en_GB"))) }
    private static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    private func count(_ n: Int, _ thing: String) -> String { "\(n) \(thing)\(n == 1 ? "" : "s")" }
    private static func list(_ items: [String]) -> String {
        items.count < 2 ? items.joined() : items.dropLast().joined(separator: ", ") + " and " + items.last!
    }
}

@MainActor
final class Assistant {
    static let calendarSetting = "useCalendar"

    private let store: StatsStore
    private let notes: Notes
    private let speaker = Speaker()

    init(store: StatsStore, notes: Notes) {
        self.store = store
        self.notes = notes
    }

    func today() async -> Today {
        await store.reload()
        var today = Today()
        today.words = store.summary.lastDays.last?.words ?? 0
        today.topApp = store.topAppToday.map { AppInfo.find($0).name }
        today.streak = store.summary.streak
        today.notes = notes.all.filter { Calendar.current.isDateInToday($0.date) }.count
        if let power = Self.power() { (today.battery, today.charging) = power }
        if UserDefaults.standard.bool(forKey: Self.calendarSetting) { (today.events, today.reminders) = await Self.diary() }
        return today
    }

    func reply(to question: String) async -> String {
        let today = await today()
        if let known = today.answer(question) { return known }
        do { return try await Rewriter.answer(question, knowing: today.briefing(home: false)) } catch Rewriter.Problem.unavailable {
            return "I need Apple Intelligence, or a model in LM Studio or Ollama, to answer that."
        } catch { return "Sorry, I couldn't work that out." }
    }

    func say(_ text: String, showing: @escaping (String) -> Void) async { await speaker.say(text, showing: showing) }
    func hush() { speaker.hush() }

    static func askForCalendar() async -> Bool {
        let diary = EKEventStore()
        let events = (try? await diary.requestFullAccessToEvents()) ?? false
        let reminders = (try? await diary.requestFullAccessToReminders()) ?? false
        return events || reminders
    }

    private static func diary() async -> ([(title: String, start: Date)]?, [String]?) {
        let diary = EKEventStore()
        let start = Calendar.current.startOfDay(for: .now), end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        var events: [(title: String, start: Date)]?
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
            events = diary.events(matching: diary.predicateForEvents(withStart: start, end: end, calendars: nil))
                .filter { !$0.isAllDay }.map { ($0.title ?? "something", $0.startDate) }
        }
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return (events, nil) }
        let due = diary.predicateForIncompleteReminders(withDueDateStarting: nil, ending: end, calendars: nil)
        let reminders: [String] = await withCheckedContinuation { done in
            diary.fetchReminders(matching: due) { done.resume(returning: ($0 ?? []).compactMap(\.title)) }
        }
        return (events, reminders)
    }

    private static func power() -> (Int?, Bool)? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let level = details[kIOPSCurrentCapacityKey] as? Int else { continue }
            return (level, details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}

/// Speaks with a voice that is already on the Mac.
@MainActor
private final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var finished: CheckedContinuation<Void, Never>?
    private var showing: (String) -> Void = { _ in }

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func say(_ text: String, showing: @escaping (String) -> Void) async {
        hush()
        self.showing = showing
        let line = AVSpeechUtterance(string: text)
        line.voice = Self.voice
        line.rate = 0.52
        await withCheckedContinuation { done in
            finished = done
            synthesizer.speak(line)
        }
    }

    func hush() {
        synthesizer.stopSpeaking(at: .immediate)
        done()
    }

    private func done() {
        finished?.resume()
        finished = nil
    }

    /// The best British voice installed, and Daniel if several are equally good.
    private static let voice: AVSpeechSynthesisVoice? = AVSpeechSynthesisVoice.speechVoices()
        .filter { $0.language == "en-GB" }
        .max { ($0.quality.rawValue, $0.name.hasPrefix("Daniel") ? 1 : 0) < ($1.quality.rawValue, $1.name.hasPrefix("Daniel") ? 1 : 0) }
        ?? AVSpeechSynthesisVoice(language: "en-GB")

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance) {
        let soFar = (utterance.speechString as NSString).substring(to: min(NSMaxRange(range), (utterance.speechString as NSString).length))
        Task { @MainActor in showing(soFar) }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { Task { @MainActor in done() } }
}
