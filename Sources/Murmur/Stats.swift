import Foundation
import Observation

/// Totals for one calendar day.
struct DayTotal: Codable, Equatable {
    var words = 0
    var dictations = 0
    var seconds = 0.0
    /// Words by app bundle ID.
    var apps: [String: Int] = [:]

    mutating func add(_ other: DayTotal) {
        words += other.words
        dictations += other.dictations
        seconds += other.seconds
        apps.merge(other.apps, uniquingKeysWith: +)
    }
}

/// Everything the dashboard shows, worked out from day totals.
struct StatsSummary: Equatable {
    struct Day: Identifiable, Equatable { var id: Date { date }; let date: Date; let words: Int }
    struct App: Identifiable, Equatable { let id: String; let words: Int; let share: Double }

    static let typingSpeed = 40.0 // words per minute, a common average

    var words = 0
    var wordsThisWeek = 0
    var wordsPerMinute = 0
    var secondsSaved = 0.0
    var streak = 0
    var longestStreak = 0
    var lastDays: [Day] = []
    var topApps: [App] = []

    init() {}

    init(days: [String: DayTotal], today: Date, calendar: Calendar = .current) {
        var all = DayTotal()
        days.values.forEach { all.add($0) }
        words = all.words
        if all.seconds > 0 { wordsPerMinute = Int((Double(words) / (all.seconds / 60)).rounded()) }
        secondsSaved = max(0, Double(words) / Self.typingSpeed * 60 - all.seconds)

        let start = calendar.startOfDay(for: today)
        func wordsOn(_ daysAgo: Int) -> (Date, Int) {
            let date = calendar.date(byAdding: .day, value: -daysAgo, to: start)!
            return (date, days[Self.key(date, calendar)]?.words ?? 0)
        }
        lastDays = (0..<30).reversed().map { let (date, words) = wordsOn($0); return Day(date: date, words: words) }
        wordsThisWeek = lastDays.suffix(7).reduce(0) { $0 + $1.words }

        // Today only counts against the streak once it is over.
        var ago = wordsOn(0).1 > 0 ? 0 : 1
        while wordsOn(ago).1 > 0 { streak += 1; ago += 1 }

        var run = 0
        var previous: Date?
        for date in days.filter({ $0.value.words > 0 }).keys.compactMap({ Self.date($0, calendar) }).sorted() {
            let follows = previous.map { calendar.date(byAdding: .day, value: 1, to: $0) == date } ?? false
            run = follows ? run + 1 : 1
            longestStreak = max(longestStreak, run)
            previous = date
        }

        let appTotal = Double(max(all.apps.values.reduce(0, +), 1))
        topApps = all.apps.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(5)
            .map { App(id: $0.key, words: $0.value, share: Double($0.value) / appTotal) }
    }

    static func key(_ date: Date, _ calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func date(_ key: String, _ calendar: Calendar = .current) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
}

/// Reads Spokenly's daily counts. It never changes Spokenly's files.
enum SpokenlyImport {
    private struct File: Decodable {
        struct Day: Decodable { var words: Int?; var dictations: Int?; var audio_seconds: Double?; var apps: [String: Int]? }
        var days: [String: Day]
    }

    static func parse(_ data: Data) throws -> [String: DayTotal] {
        try JSONDecoder().decode(File.self, from: data).days.mapValues {
            DayTotal(words: $0.words ?? 0, dictations: $0.dictations ?? 0, seconds: $0.audio_seconds ?? 0, apps: $0.apps ?? [:])
        }
    }

    /// Keeps the fuller version of each day, so past numbers survive if Spokenly is deleted.
    static func merge(_ saved: [String: DayTotal], _ fresh: [String: DayTotal]) -> [String: DayTotal] {
        saved.merging(fresh) { $1.words >= $0.words ? $1 : $0 }
    }

    static func refresh() -> [String: DayTotal] {
        let support = URL.applicationSupportDirectory
        let copy = support.appending(path: "Murmur/spokenly-days.json")
        let saved = (try? JSONDecoder().decode([String: DayTotal].self, from: Data(contentsOf: copy))) ?? [:]
        guard let data = try? Data(contentsOf: support.appending(path: "Spokenly/dictation_stats_local.json")),
              let fresh = try? parse(data) else { return saved }
        let merged = merge(saved, fresh)
        if merged != saved, let out = try? JSONEncoder().encode(merged) {
            try? FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? out.write(to: copy, options: .atomic)
        }
        return merged
    }
}

@MainActor @Observable
final class StatsStore {
    private(set) var summary = StatsSummary()

    /// Made-up numbers, for pictures.
    func show(_ sample: StatsSummary) { summary = sample }

    func reload() async {
        summary = await Task.detached(priority: .userInitiated) {
            var days = SpokenlyImport.refresh()
            for r in StatsLog.read() {
                days[StatsSummary.key(r.date), default: DayTotal()].add(
                    DayTotal(words: r.words, dictations: 1, seconds: r.seconds, apps: r.appID.map { [$0: r.words] } ?? [:]))
            }
            return StatsSummary(days: days, today: .now)
        }.value
    }
}
