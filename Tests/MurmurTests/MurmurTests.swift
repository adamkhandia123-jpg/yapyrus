import CoreGraphics
import Foundation
import Testing
@testable import Murmur

struct KeyGestureTests {
    let optionDown = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | KeyGesture.rightOptionFlag)

    @Test func tapToggles() {
        var g = KeyGesture()
        #expect(g.handle(type: .flagsChanged, key: 61, flags: optionDown, time: 0, presses: 0, mode: .idle).action == nil)
        let up = g.handle(type: .flagsChanged, key: 61, flags: [], time: 0.1, presses: 0, mode: .idle)
        #expect(up.action == .toggle)
        #expect(!up.swallow)
    }

    @Test func holdDoesNothing() {
        var g = KeyGesture()
        _ = g.handle(type: .flagsChanged, key: 61, flags: optionDown, time: 0, presses: 0, mode: .idle)
        #expect(g.handle(type: .flagsChanged, key: 61, flags: [], time: 1, presses: 0, mode: .idle).action == nil)
    }

    @Test func typingAnAccentDoesNothing() {
        var g = KeyGesture()
        _ = g.handle(type: .flagsChanged, key: 61, flags: optionDown, time: 0, presses: 7, mode: .idle)
        #expect(g.handle(type: .flagsChanged, key: 61, flags: [], time: 0.2, presses: 8, mode: .idle).action == nil)
    }

    @Test func leftOptionDoesNothing() {
        var g = KeyGesture()
        let left = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | 0x20)
        _ = g.handle(type: .flagsChanged, key: 58, flags: left, time: 0, presses: 0, mode: .idle)
        #expect(g.handle(type: .flagsChanged, key: 58, flags: [], time: 0.1, presses: 0, mode: .idle).action == nil)
    }

    @Test func enterIsUntouchedWhenIdle() {
        var g = KeyGesture()
        let r = g.handle(type: .keyDown, key: 36, flags: [], time: 0, presses: 0, mode: .idle)
        #expect(r.action == nil && !r.swallow)
        #expect(!g.handle(type: .keyUp, key: 36, flags: [], time: 0.1, presses: 0, mode: .idle).swallow)
    }

    @Test func enterSendsOnceAndIsHidden() {
        var g = KeyGesture()
        let down = g.handle(type: .keyDown, key: 36, flags: [], time: 0, presses: 0, mode: .listening)
        #expect(down.action == .send && down.swallow)
        let again = g.handle(type: .keyDown, key: 36, flags: [], time: 0.3, presses: 0, mode: .transcribing)
        #expect(again.action == nil && again.swallow)
        #expect(g.handle(type: .keyUp, key: 36, flags: [], time: 0.4, presses: 0, mode: .idle).swallow)
        #expect(!g.handle(type: .keyDown, key: 36, flags: [], time: 1, presses: 0, mode: .idle).swallow)
    }

    @Test func shiftEnterPassesThrough() {
        var g = KeyGesture()
        let r = g.handle(type: .keyDown, key: 36, flags: .maskShift, time: 0, presses: 0, mode: .listening)
        #expect(r.action == nil && !r.swallow)
    }

    @Test func escapeCancelsOnlyWhileListening() {
        var g = KeyGesture()
        #expect(g.handle(type: .keyDown, key: 53, flags: [], time: 0, presses: 0, mode: .listening).action == .cancel)
        _ = g.handle(type: .keyUp, key: 53, flags: [], time: 0.1, presses: 0, mode: .idle)
        #expect(!g.handle(type: .keyDown, key: 53, flags: [], time: 1, presses: 0, mode: .idle).swallow)
    }
}

struct StatsLogTests {
    @Test func countsAndAppends() throws {
        #expect(StatsLog.wordCount("Hello there, it's me.") == 4)
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).jsonl")
        defer { try? FileManager.default.removeItem(at: file) }
        for n in 1...2 {
            try StatsLog.add(DictationRecord(date: .now, words: n, seconds: 1, appID: nil), to: file)
        }
        #expect(try String(contentsOf: file, encoding: .utf8).split(separator: "\n").count == 2)
    }
}

struct SummaryTests {
    let calendar = Calendar.current
    let today = StatsSummary.date("2026-12-28")!

    @Test func totalsStreakAndSpeed() {
        let days = [
            "2026-12-20": DayTotal(words: 100, dictations: 1, seconds: 60, apps: ["a": 100]),
            "2026-12-26": DayTotal(words: 200, dictations: 1, seconds: 60, apps: ["b": 200]),
            "2026-12-27": DayTotal(words: 100, dictations: 1, seconds: 60, apps: ["a": 40, "b": 60]),
        ]
        let s = StatsSummary(days: days, today: today)
        #expect(s.words == 400)
        #expect(s.wordsPerMinute == 133)
        #expect(s.secondsSaved == 420) // 10 minutes typing, less 3 speaking
        #expect(s.streak == 2 && s.longestStreak == 2) // nothing yet today keeps the streak
        #expect(s.wordsThisWeek == 300)
        #expect(s.lastDays.count == 30 && s.lastDays.last?.date == today)
        #expect(s.topApps.map(\.id) == ["b", "a"])
    }

    @Test func emptyIsAllZero() {
        let s = StatsSummary(days: [:], today: today)
        #expect(s.words == 0 && s.streak == 0 && s.wordsPerMinute == 0 && s.topApps.isEmpty)
    }

    @Test func importKeepsPastDays() throws {
        let fresh = try SpokenlyImport.parse(Data(#"{"days":{"2026-12-27":{"words":5,"dictations":1,"audio_seconds":2.5,"apps":{"x":5}}},"other":1}"#.utf8))
        #expect(fresh["2026-12-27"] == DayTotal(words: 5, dictations: 1, seconds: 2.5, apps: ["x": 5]))
        let saved = ["2026-12-01": DayTotal(words: 9), "2026-12-27": DayTotal(words: 2)]
        let merged = SpokenlyImport.merge(saved, fresh)
        #expect(merged["2026-12-01"]?.words == 9 && merged["2026-12-27"]?.words == 5)
    }
}

struct LevelTrackTests {
    @Test func risesQuicklyAndFallsGently() {
        let track = LevelTrack()
        track.source = { 1 }
        #expect(track.next() == 0.75)
        track.source = { 0 }
        #expect(abs(track.next() - 0.45) < 0.001)
        track.source = { 9 }
        for _ in 0..<20 { #expect(track.next() <= 1) }
    }
}

struct LiveTextTests {
    @Test func holdsBackAnUnconfirmedWord() {
        #expect(LiveText.steady("the dashboard to fine", previous: "the dashboard to") == "the dashboard to")
        #expect(LiveText.steady("the dashboard to feel.", previous: "the dashboard to feel") == "the dashboard to feel.")
        #expect(LiveText.steady("Yes", previous: "") == "")
        #expect(LiveText.steady("", previous: "a") == "")
    }

    @Test @MainActor func longDictationsKeepOnlyTheEnd() {
        let words = (1...200).map(String.init)
        let tail = PanelModel.tail(words.joined(separator: " ")).split(separator: " ")
        #expect(tail.last == "200" && tail.count == 80)
        #expect(PanelModel.tail("one two") == "one two")
    }

    @Test @MainActor func panelGrowsAndNeverShrinksMidDictation() {
        let model = PanelModel()
        model.showLive("Short")
        #expect(model.liveLines == 1)
        model.showLive(String(repeating: "many more words ", count: 30))
        #expect(model.liveLines == 3)
        model.showLive("Short again")
        #expect(model.liveLines == 3)
        model.begin(for: nil)
        #expect(model.liveLines == 0 && model.liveText.isEmpty)
    }
}

@MainActor struct HistoryTests {
    @Test func deletesAfterTwentyMinutes() {
        let history = History()
        let start = Date.now
        history.add("old", appID: nil, at: start)
        history.add("new", appID: nil, at: start.addingTimeInterval(600))
        history.deleteExpired(now: start.addingTimeInterval(1199))
        #expect(history.entries.map(\.text) == ["new", "old"])
        history.deleteExpired(now: start.addingTimeInterval(1200))
        #expect(history.entries.map(\.text) == ["new"])
        history.deleteExpired(now: start.addingTimeInterval(1800))
        #expect(history.entries.isEmpty)
    }

    @Test func cleansUpByItself() async throws {
        let history = History()
        history.add("about to expire", appID: nil, at: .now.addingTimeInterval(-History.lifetime + 0.2))
        #expect(history.entries.count == 1)
        try await Task.sleep(for: .seconds(1.6))
        #expect(history.entries.isEmpty)
    }
}

struct TidyUpTests {
    @Test(arguments: [
        ("Um, let's meet at 2, actually 3.", "Let's meet at 3."),
        ("I, uh, think we should go", "I think we should go"),
        ("So um yeah make it blue", "So yeah make it blue"),
        ("I want to I want to go home", "I want to go home"),
        ("Can can you check the the chart?", "Can you check the chart?"),
        ("See you on Monday, no, Tuesday.", "See you on Tuesday."),
        ("Move it to the top. Um, then stop.", "Move it to the top. Then stop."),
        ("That's it, um.", "That's it."),
        ("Uh", ""),
    ])
    func tidies(_ heard: String, _ tidy: String) { #expect(TidyUp.clean(heard) == tidy) }

    @Test(arguments: [
        "I actually like it.", "It was very very good.", "She said that that was fine.", "No no no, stop.",
        "Call 020 020 1234.", "The number is 5 5 5.", "Bring an umbrella to the museum.", "I have two dogs. Two cats too.",
        "Is it 3 or 4?", "Yes. Yes, do it.", "Version 1.2.3 is out.", "There's no two ways about it.", "Go to example.com now.",
        "He had had enough.", "May I come in?",
    ])
    func leavesAlone(_ text: String) { #expect(TidyUp.clean(text) == text) }

    @Test func leavesOtherLanguagesAlone() {
        let german = "Wir treffen uns heute Abend um acht Uhr am Bahnhof."
        #expect(TidyUp.apply(german) == german)
    }
}

struct DoubleTapTests {
    let down = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | KeyGesture.rightOptionFlag)

    private func tap(_ g: inout KeyGesture, at time: Double, mode: DictationMode) -> KeyAction? {
        _ = g.handle(type: .flagsChanged, key: 61, flags: down, time: time, presses: 0, mode: mode)
        return g.handle(type: .flagsChanged, key: 61, flags: [], time: time + 0.05, presses: 0, mode: mode).action
    }

    @Test func quickSecondTapMakesANote() {
        var g = KeyGesture()
        #expect(tap(&g, at: 0, mode: .idle) == .toggle)
        #expect(tap(&g, at: 0.2, mode: .listening) == .note)
        #expect(tap(&g, at: 0.4, mode: .listening) == .toggle)
    }

    @Test func slowSecondTapFinishes() {
        var g = KeyGesture()
        #expect(tap(&g, at: 0, mode: .idle) == .toggle)
        #expect(tap(&g, at: 2, mode: .listening) == .toggle)
    }
}

@MainActor struct NotesTests {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID())/notes.json")

    @Test func savesEditsAndReloads() {
        let notes = Notes(file: file)
        notes.add("first")
        notes.add("second")
        notes.edit(notes.all[1].id, "first, changed")
        notes.save()
        #expect(Notes(file: file).all.map(\.text) == ["second", "first, changed"])
    }

    @Test func deleteCanBeUndoneInPlace() {
        let notes = Notes(file: file)
        for text in ["a", "b", "c"] { notes.add(text) }
        notes.delete(notes.all[1])
        #expect(Notes(file: file).all.map(\.text) == ["c", "a"])
        notes.undoDelete()
        #expect(Notes(file: file).all.map(\.text) == ["c", "b", "a"])
        #expect(notes.lastDeleted == nil)
    }

    @Test func damagedFileIsKept() throws {
        let folder = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: file)
        #expect(Notes(file: file).all.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).contains { $0.contains("damaged") })
    }
}

struct WordsTests {
    let entries = [Words.Entry(say: "my address", type: "12 Example Street, London"), Words.Entry(say: "my", type: "MY"),
                   Words.Entry(say: "jon smith", type: "John Smyth"), Words.Entry(say: "C++", type: "C++"),
                   Words.Entry(say: "costs", type: "$1 \\ each")]

    @Test(arguments: [
        ("My address.", "12 Example Street, London"),
        ("Send it to my address, please.", "Send it to 12 Example Street, London, please."),
        ("Ask Jon Smith about my dog.", "Ask John Smyth about MY dog."),
        ("Ask Jon, Smith.", "Ask John Smyth."),
        ("The mystery of army life.", "The mystery of army life."),
        ("It costs a lot.", "It $1 \\ each a lot."),
        ("Nothing here.", "Nothing here."),
    ])
    func replaces(_ heard: String, _ typed: String) { #expect(Words.apply(entries, to: heard) == typed) }

    @Test @MainActor func savesAndReplacesDuplicates() {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID())/words.json")
        let words = Words(file: file)
        words.add(say: " Email ", type: "a@example.com")
        words.add(say: "email", type: "b@example.com")
        words.add(say: "...", type: "ignored")
        #expect(Words(file: file).entries.map(\.type) == ["b@example.com"])
    }
}

struct CommandTests {
    @Test(arguments: [
        ("Murmur, open safari.", Command.open("safari")), ("Hey murmur, search for train times.", .search("train times")),
        ("Murmur open notes.", .notes), ("Murmur, make this shorter.", .rewrite("make this shorter")),
        ("Murmur, please translate this to French.", .rewrite("translate this to French")),
        ("Murmur, undo that.", .press(.undo)), ("Murmur, volume down.", .media(.quieter)), ("OK Murmur, launch Final Cut Pro", .open("Final Cut Pro")),
    ])
    func understands(_ said: String, _ command: Command) { #expect(Command.parse(said) == command) }

    @Test(arguments: ["Murmur is a great app.", "Open Safari.", "I heard a murmur, open the door.", "Murmur.", "Murmuring is rude.",
                      "Murmur, that's a nice word.", "Make this shorter."])
    func typesEverythingElse(_ said: String) { #expect(Command.parse(said) == nil) }

    @Test func acceptsNearMissesOnlyForClearRequests() {
        let known: (String) -> Bool = { $0.lowercased() == "safari" }
        #expect(Command.parse("Moma, open Safari", appExists: known) == .open("Safari"))
        #expect(Command.parse("A member, open notes.", appExists: known) == .notes)
        #expect(Command.parse("Memor, make this shorter.", appExists: known) == .rewrite("make this shorter"))
        for said in ["Mama, open the door.", "Remember, make this a priority.", "Remember to open Safari.", "Remember, look up the address.",
                     "Memo, fix the printer today.", "A member of staff called."] {
            #expect(Command.parse(said, appExists: known) == nil)
        }
    }

    @Test func findsApps() {
        let names = ["Safari", "Notes", "Notion", "Final Cut Pro", "Google Chrome", "TV", "FaceTime", "Photos", "Photo Booth"]
        #expect(AppFinder.best("safari", in: names) == "Safari")
        #expect(AppFinder.best("chrome", in: names) == "Google Chrome")
        #expect(AppFinder.best("the notes app", in: names) == "Notes")
        #expect(AppFinder.best("face time", in: names) == "FaceTime")
        #expect(AppFinder.best("final cut", in: names) == "Final Cut Pro")
        #expect(AppFinder.best("tv", in: names) == "TV")
        #expect(AppFinder.best("spreadsheet", in: names) == nil)
        #expect(AppFinder.best("t", in: names) == nil)
    }
}

struct ConfinementTests {
    @Test func fileNamesCannotChangeTheRules() {
        let rules = Confinement.profile(home: "/Users/x", file: #"/tmp/a")(allow network*)("b\.wav"#)
        #expect(rules.contains(#"(literal "/tmp/a\")(allow network*)(\"b\\.wav")"#))
    }
}

@MainActor struct DockTests {
    @Test func stretchesPastTheEndsButNeverFar() {
        #expect(Dock.stretch(1.4) == 1.4)
        #expect(Dock.stretch(0) == 0 && Dock.stretch(3) == 3)
        #expect(Dock.stretch(-0.5) < 0 && Dock.stretch(-50) > -0.3)
        #expect(Dock.stretch(3.5) > 3 && Dock.stretch(50) < 3.3)
    }
}
