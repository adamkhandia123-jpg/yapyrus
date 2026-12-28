import AppKit
import Foundation
import Testing
@testable import Yapyrus

struct KeyGestureTests {
    let optionDown = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | TalkKey.rightOption.flag)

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
    let down = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | TalkKey.rightOption.flag)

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
        ("Papyrus, open safari.", Command.open("safari")), ("Hey papyrus, search for train times.", .search("train times")),
        ("Papyrus, open my notes.", .notes), ("Papyrus, make this shorter.", .rewrite("make this shorter")),
        ("Papyrus, please translate this to French.", .rewrite("translate this to French")),
        ("Papyrus, undo that.", .press(.undo)), ("Papyrus, volume down.", .media(.quieter)), ("OK Papyrus, launch Final Cut Pro", .open("Final Cut Pro")),
        ("Papyrus, run the Morning Lights shortcut.", .shortcut("Morning Lights")), ("Papyrus run Focus.", .shortcut("Focus")),
    ])
    func understands(_ said: String, _ command: Command) { #expect(Command.parse(said) == command) }

    @Test(arguments: [
        ("Papyrus, put Safari on the left.", Command.window(.left, app: "Safari")), ("Papyrus, move this to my other screen.", .window(.nextScreen, app: nil)),
        ("Papyrus, make this window bigger.", .window(.bigger, app: nil)), ("Papyrus, snap Notes to the top right corner.", .window(.topRight, app: "Notes")),
        ("Papyrus, maximize.", .window(.full, app: nil)), ("Papyrus, minimise the Notes window.", .window(.away, app: "Notes")),
        ("Papyrus, center it.", .window(.centre, app: nil)), ("Papyrus, make this full screen.", .window(.full, app: nil)),
        ("Papyrus, move Final Cut Pro to the right side of the screen.", .window(.right, app: "Final Cut Pro")),
        ("Papyrus, click Send.", .click("Send")), ("Papyrus, press the Save button.", .click("Save")), ("Papyrus, scroll down.", .scroll(.down)),
        ("Papyrus, open Safari and Notes.", .several([.open("Safari"), .open("Notes")])),
        ("Papyrus, put Safari on the left and Notes on the right.", .several([.window(.left, app: "Safari"), .window(.right, app: "Notes")])),
        ("Papyrus, open Safari and then put it on the left.", .several([.open("Safari"), .window(.left, app: "Safari")])),
        ("Papyrus, open Safari, open Notes and scroll down.", .several([.open("Safari"), .open("Notes"), .scroll(.down)])),
        ("Papyrus, make this shorter and friendlier.", .rewrite("make this shorter and friendlier")),
    ])
    func controlsTheScreen(_ said: String, _ command: Command) { #expect(Command.parse(said) == command) }

    @Test(arguments: ["Yapyrus, open Safari.", "Yapirus, open Safari", "Papyarus open Safari.", "Hey Papirus, open Safari"])
    func knowsItsName(_ said: String) { #expect(Command.parse(said) == .open("Safari") || Command.parse(said) == .open("safari")) }

    @Test(arguments: ["Papyrus is an old kind of paper.", "Open Safari.", "I read about papyrus, open the book.", "Papyrus.", "Papyrus, that's a nice word.",
                      "Make this shorter.", "Paper is open.", "Papers, open the drawer."])
    func typesEverythingElse(_ said: String) { #expect(Command.parse(said) == nil) }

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
        let last = Double(Page.allCases.count - 1)
        #expect(Dock.stretch(1.4) == 1.4)
        #expect(Dock.stretch(0) == 0 && Dock.stretch(4) == 4)
        #expect(Dock.stretch(-0.5) < 0 && Dock.stretch(-50) > -0.3)
        #expect(Dock.stretch(last + 0.5) > last && Dock.stretch(50) < last + 0.3)
    }
}

struct RewriterTests {
    @Test func dropsThinkingAndMarkers() {
        #expect(Rewriter.tidy("<think>Hmm,\nshorter.</think>\n<text>\nHi Sam.\n</text>") == "Hi Sam.")
        #expect(Rewriter.tidy("  Plain.  ") == "Plain.")
    }
}

struct WindowTests {
    let screen = CGRect(x: 100, y: 30, width: 1000, height: 800)
    let now = CGRect(x: 200, y: 100, width: 400, height: 300)

    @Test func placesFillTheRightPart() {
        #expect(Place.left.frame(in: screen, from: now) == CGRect(x: 100, y: 30, width: 500, height: 800))
        #expect(Place.bottomRight.frame(in: screen, from: now) == CGRect(x: 600, y: 430, width: 500, height: 400))
        #expect(Place.full.frame(in: screen, from: now) == screen)
        #expect(Place.centre.frame(in: screen, from: now) == CGRect(x: 400, y: 280, width: 400, height: 300))
        for place in [Place.bigger, .smaller, .centre] {
            #expect(screen.contains(place.frame(in: screen, from: CGRect(x: 90, y: 20, width: 990, height: 795))))
        }
    }

    @Test func picksTheDisplayHoldingTheWindow() {
        let displays = [CGRect(x: 0, y: 0, width: 1500, height: 1000), CGRect(x: 1500, y: 0, width: 2000, height: 1200), CGRect(x: -1200, y: 100, width: 1200, height: 900)]
        #expect(Displays.best(for: CGRect(x: 1400, y: 10, width: 600, height: 400), in: displays) == 1)
        #expect(Displays.best(for: CGRect(x: -900, y: 200, width: 600, height: 400), in: displays) == 2)
        #expect(Displays.best(for: CGRect(x: 10, y: 10, width: 600, height: 400), in: displays) == 0)
        #expect(Displays.best(for: CGRect(x: 9000, y: 9000, width: 10, height: 10), in: displays) == nil)
    }
}

@MainActor struct PlacementTests {
    @Test func everyStyleStaysOnTheScreen() throws {
        let screen = try #require(NSScreen.screens.first)
        let corners = [CGPoint(x: screen.frame.minX, y: screen.visibleFrame.minY), CGPoint(x: screen.frame.maxX, y: screen.frame.maxY - 60)]
        for style in DisplayStyle.allCases {
            for corner in corners {
                let caret = CGRect(origin: corner, size: CGSize(width: 1, height: 18))
                let place = NotchGeometry(screen: screen, style: style, caret: caret)
                #expect(place.style != .automatic)
                let frame = place.frame(on: screen, caret: caret)
                // The window is wider than what's drawn: at most 400 points, in the middle.
                let drawn = place.style == .edge || place.style == .orb ? frame : frame.insetBy(dx: 80, dy: 0)
                #expect(drawn.minX >= screen.frame.minX && drawn.maxX <= screen.frame.maxX)
            }
        }
    }

    @Test func cursorStyleFlipsUpNearTheBottom() throws {
        let screen = try #require(NSScreen.screens.first)
        func up(_ y: CGFloat) -> Bool { NotchGeometry(screen: screen, style: .cursor, caret: CGRect(x: 300, y: y, width: 1, height: 18)).growsUp }
        #expect(up(screen.visibleFrame.minY + 40) && !up(screen.visibleFrame.maxY - 100))
        #expect(NotchGeometry(screen: screen, style: .cursor, caret: nil).style != .cursor)
    }
}

@MainActor struct NotesExportTests {
    @Test func makesAMarkdownList() {
        let notes = Notes(file: FileManager.default.temporaryDirectory.appending(path: "\(UUID())/notes.json"))
        notes.add("Buy milk\nand eggs")
        #expect(notes.markdown.hasPrefix("- 20") && notes.markdown.hasSuffix(": Buy milk\n  and eggs"))
    }
}

struct ClapTests {
    /// Pink-ish crackle that dies away, over a quiet room.
    private func sound(claps: [Double], length: Double, room: Float = 0.002, fade: Double = 0.012, loud: Float = 0.6) -> [Float] {
        var samples: [Float] = []
        for i in 0..<Int(length * 16_000) {
            let t = Double(i) / 16_000
            var value = Float.random(in: -room...room)
            for clap in claps where t >= clap {
                let left = Float(exp(-(t - clap) / fade))
                value += Float.random(in: -loud...loud) * left
            }
            samples.append(value)
        }
        return samples
    }

    private func count(_ samples: [Float]) -> Int {
        var detector = ClapDetector(), found = 0
        for start in stride(from: 0, to: samples.count, by: 341) where detector.hear(Array(samples[start..<min(start + 341, samples.count)])) { found += 1 }
        return found
    }

    @Test(arguments: [0.18, 0.3, 0.45, 0.65]) func hearsTwoClaps(gap: Double) { #expect(count(sound(claps: [1, 1 + gap], length: 3)) == 1) }
    @Test func hearsThemInANoisyRoom() { #expect(count(sound(claps: [1.5, 1.85], length: 3, room: 0.02)) == 1) }

    @Test func ignoresOneThreeAndApplause() {
        #expect(count(sound(claps: [1], length: 3)) == 0)
        #expect(count(sound(claps: [1, 2.2], length: 4)) == 0)
        #expect(count(sound(claps: [1, 1.3, 1.6], length: 4)) == 0)
        #expect(count(sound(claps: (0..<14).map { 1 + Double($0) * 0.21 }, length: 6)) == 0)
    }

    @Test func ignoresLongNoisesAndHums() {
        #expect(count(sound(claps: [1, 1.4], length: 4, fade: 0.2)) == 0)
        var hum: [Float] = []
        for i in 0..<48_000 {
            let loud: Float = (i / 6_000) % 2 == 0 ? 0.5 : 0.001
            hum.append(Float(sin(Double(i) * 0.05)) * loud)
        }
        #expect(count(hum) == 0)
    }
}

struct AssistantTests {
    private var today: Today {
        var t = Today()
        t.now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 14, minute: 5))!
        t.words = 2652
        t.topApp = "Claude"
        t.streak = 27
        return t
    }

    @Test func sumsUpTheDay() {
        var t = today
        t.notes = 1
        t.battery = 18
        t.events = [("Lunch", t.now.addingTimeInterval(-3600)), ("Dentist", t.now.addingTimeInterval(3600))]
        t.reminders = ["Buy milk", "Ring Mum"]
        let said = t.briefing(home: true)
        #expect(said.hasPrefix("Welcome home. It's "))
        for part in ["Monday", "1 thing left", "Next is Dentist", "2 reminders due: Buy milk and Ring Mum.", "2,652 words today, mostly in Claude.", "27 days in a row", "1 note.", "18 percent"] {
            #expect(said.contains(part), "\(part) in \(said)")
        }
        #expect(today.briefing(home: false).hasPrefix("Good afternoon."))
        #expect(!today.briefing(home: false).contains("calendar"))
    }

    @Test func answersSimpleQuestionsItself() {
        #expect(today.answer("What time is it?")?.hasPrefix("It's") == true)
        #expect(today.answer("what's the date")?.contains("28 December") == true)
        #expect(today.answer("Who wrote Hamlet?") == nil)
    }

    @Test(arguments: ["Wake up, daddy's home.", "Wake up daddy’s home", "Daddy's home.", "Give me an update.", "What's happening today?", "Good evening.",
                      "Give me an update on everything that's happened today.", "Catch me up"])
    func knowsWhenToBrief(_ said: String) {
        guard case .briefing = Command.handsFree(said) else { Issue.record("\(said)"); return }
        guard case .briefing = Command.parse("Papyrus, " + said) else { Issue.record("Papyrus, \(said)"); return }
    }

    @Test func handsFreeTreatsTheRestAsQuestions() {
        #expect(Command.handsFree("Open Safari.") == .open("Safari"))
        #expect(Command.handsFree("Is a tomato a fruit?") == .ask("Is a tomato a fruit"))
        #expect(Command.parse("Papyrus, who wrote Hamlet?") == .ask("who wrote Hamlet"))
        #expect(Command.handsFree(" . ") == nil)
    }
}

struct TalkKeyTests {
    @Test(arguments: TalkKey.allCases) func everyKeyWorks(_ key: TalkKey) {
        var g = KeyGesture()
        g.talkKey = key
        let down = CGEventFlags(rawValue: key.modifier.rawValue | key.flag)
        #expect(g.handle(type: .flagsChanged, key: key.code, flags: down, time: 0, presses: 0, mode: .idle).action == nil)
        #expect(g.handle(type: .flagsChanged, key: key.code, flags: [], time: 0.1, presses: 0, mode: .idle).action == .toggle)
        // Used for a shortcut, such as Command-C.
        _ = g.handle(type: .flagsChanged, key: key.code, flags: down, time: 2, presses: 0, mode: .idle)
        #expect(g.handle(type: .flagsChanged, key: key.code, flags: [], time: 2.1, presses: 1, mode: .idle).action == nil)
    }

    @Test func spotsTheAppThatAlsoOpened() {
        func window(_ id: Int, _ owner: pid_t, _ name: String) -> KeyClash.Window { .init(id: id, owner: owner, name: name) }
        let open = [window(1, 10, "Safari"), window(2, 99, "Yapyrus")]
        #expect(KeyClash.culprit(before: [1], after: open, me: 99) == nil)
        #expect(KeyClash.culprit(before: [1], after: open + [window(3, 5, "Control Centre")], me: 99) == nil)
        #expect(KeyClash.culprit(before: [1], after: open + [window(4, 20, "Claude")], me: 99) == "Claude")
    }
}

struct WakeTests {
    @Test func hearsThePhraseOnlyAtTheStart() {
        #expect(Wake.rest(of: "Wake up!", after: "Wake up") == "")
        #expect(Wake.rest(of: "Wake up, daddy's home.", after: "wake up") == "daddy's home")
        #expect(Wake.rest(of: "Hey Jarvis, open Safari.", after: "Jarvis") == "open Safari")
        #expect(Wake.rest(of: "Javis, open Safari.", after: "Jarvis") == "open Safari")
        #expect(!Phrase.alike("make", "wake") && !Phrase.alike("jarvis", "travis") && Phrase.alike("jarviss", "jarvis"))
        for other in ["I need to wake up early.", "Wake upstairs.", "Awake up", "Jarvis"] { #expect(Wake.rest(of: other, after: "Wake up") == nil) }
        #expect(Wake.rest(of: "anything", after: "  ") == nil)
    }

    @Test func cutsOutShortThingsPeopleSay() {
        func sound(_ parts: [(seconds: Double, loud: Float)]) -> [Float] {
            var all: [Float] = []
            for part in parts { for _ in 0..<Int(part.seconds * 16_000) { all.append(Float.random(in: -part.loud...part.loud)) } }
            return all
        }
        func said(_ samples: [Float]) -> [Int] {
            var cutter = SpeechCutter(), found: [Int] = []
            for start in stride(from: 0, to: samples.count, by: 700) {
                if let one = cutter.hear(Array(samples[start..<min(start + 700, samples.count)])) { found.append(one.count) }
            }
            return found
        }
        let one = said(sound([(1, 0.002), (1, 0.2), (1.5, 0.002)]))
        #expect(one.count == 1 && (24_000...40_000).contains(one[0]))
        #expect(said(sound([(1, 0.002), (1, 0.2), (1.2, 0.002), (0.6, 0.2), (1.2, 0.002)])).count == 2)
        #expect(said(sound([(1, 0.002), (12, 0.2), (1.5, 0.002)])).isEmpty) // a film, or a long chat
        #expect(said(sound([(5, 0.002)])).isEmpty)
    }

    @Test func answersToAnyName() {
        #expect(Command.request(in: "Jarvis, open Safari.", called: "Jarvis") == "open Safari")
        #expect(Command.request(in: "Javis, open Safari.", called: "Jarvis") == "open Safari")
        #expect(Command.request(in: "Papyrus, open Safari.", called: "Jarvis") == nil)
        #expect(Command.request(in: "Jarvis.", called: "Jarvis") == nil)
    }

    @Test @MainActor func runsYourOwnCommands() {
        let words = Words(file: FileManager.default.temporaryDirectory.appending(path: "\(UUID())/words.json"))
        words.add(say: "Movie time", type: "open TV and make it full screen", isCommand: true)
        words.add(say: "my address", type: "12 Example Street")
        #expect(words.command(for: "Movie time!") == .several([.open("TV"), .window(.full, app: "TV")]))
        #expect(words.command(for: "It's movie time now") == nil)
        #expect(words.command(for: "my address") == nil)
        #expect(words.apply(to: "Movie time. Send it to my address") == "Movie time. Send it to 12 Example Street")
        #expect(Command.known("dance for me") == nil)
    }
}

@Suite struct InstallPlaceTests {
    @Test func onlyTemporaryPlacesAreRefused() {
        #expect(InstallPlace.isTemporary("/Volumes/Yapyrus/Yapyrus.app"))
        #expect(InstallPlace.isTemporary("/private/var/folders/x/AppTranslocation/1/d/Yapyrus.app"))
        #expect(!InstallPlace.isTemporary("/Applications/Yapyrus.app"))
        #expect(!InstallPlace.isTemporary("/Users/someone/Applications/Yapyrus.app"))
    }
}

@MainActor @Suite struct NotesPageTests {
    @Test func dealsNotesAcrossColumnsInOrder() {
        let notes = ["a", "b", "c", "d", "e"].map { Note(text: $0) }
        #expect(NotesPage.deal(notes, into: 2).map { $0.map(\.text) } == [["a", "c", "e"], ["b", "d"]])
        #expect(NotesPage.deal(notes, into: 0).count == 1)
        #expect(NotesPage.deal([], into: 3) == [[], [], []])
    }

    @Test func pagesOnlyGrowWhenThereIsRoom() {
        #expect(Room(size: CGSize(width: 860, height: 640)).scale == 1)
        #expect(Room(size: CGSize(width: 1728, height: 1080)).scale > 1.2)
        #expect(Room(size: CGSize(width: 5000, height: 4000)).scale == 1.8)
    }
}

@Suite struct SetupGuideTests {
    let area = CGRect(x: 0, y: 0, width: 1500, height: 900), size = CGSize(width: 470, height: 132)

    @Test func sitsUnderSystemSettingsAndStaysOnScreen() {
        #expect(SetupGuide.spot(size: size, settings: CGRect(x: 400, y: 300, width: 700, height: 560), area: area) == CGPoint(x: 515, y: 158))
        for settings in [CGRect(x: -300, y: -200, width: 700, height: 900), CGRect(x: 1400, y: 20, width: 700, height: 800), nil] {
            let spot = SetupGuide.spot(size: size, settings: settings, area: area)
            #expect(area.contains(CGRect(origin: spot, size: size)))
        }
    }
}
