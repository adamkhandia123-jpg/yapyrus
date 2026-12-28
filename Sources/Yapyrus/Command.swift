import AppKit

/// Something said to Yapyrus itself, such as "Papyrus, open Safari".
enum Command: Equatable {
    case open(String)
    case search(String)
    case notes, dashboard
    case press(Key)
    case media(Media)
    case rewrite(String)
    case shortcut(String)
    case window(Place, app: String?)
    case click(String)
    case scroll(Scroll)
    case several([Command])
    case briefing(home: Bool)
    case ask(String)

    enum Key: Equatable { case selectAll, copy, paste, cut, undo, redo, newTab, closeTab }
    enum Media: Int, Equatable { case louder = 0, quieter = 1, mute = 7, playPause = 16, next = 17, previous = 18 }
    enum Scroll: Equatable { case up, down, top, bottom }

    static let setting = "voiceCommands"
    static var isOn: Bool { UserDefaults.standard.object(forKey: setting) as? Bool ?? true }

    static let nameSetting = "calledName"
    static let usualName = "Papyrus"
    static var name: String {
        let own = UserDefaults.standard.string(forKey: nameSetting) ?? ""
        return own.contains(where: \.isLetter) ? own : usualName
    }

    /// A command by itself, without the name first.
    static func known(_ text: String) -> Command? {
        understand(text.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,")))
    }

    static func isAddressed(_ text: String) -> Bool { request(in: text) != nil }

    /// What was said to it. "Papyrus" also matches the ways the model tends to spell it.
    static func request(in text: String, called name: String = Command.name) -> String? {
        guard name == usualName else {
            return Wake.rest(of: text, after: name).flatMap { $0.isEmpty ? nil : $0.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,")) }
        }
        let opening = #"^(?:(?:hey|ok|okay)[,\s]+)?[yp]app?[iyaeu]a?r[uioe]s+[,.!:]?\s+"#
        guard let start = text.range(of: opening, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return text[start.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
    }

    /// Anything not recognised returns nil and is typed as normal, so you can still write about papyrus.
    static func parse(_ text: String) -> Command? {
        guard let said = request(in: text) else { return nil }
        if let command = understand(said) { return command }
        let question = #"^(?:what|what's|who|who's|when|where|why|how|tell me|explain|ask)\b"#
        return said.range(of: question, options: [.regularExpression, .caseInsensitive]) == nil ? nil : .ask(said)
    }

    /// After two claps there's no need for the name, and anything unknown is a question.
    static func handsFree(_ text: String) -> Command? {
        let said = request(in: text) ?? text.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        return said.isEmpty ? nil : understand(said) ?? .ask(said)
    }

    private static func understand(_ said: String) -> Command? {
        let request = said.replacingOccurrences(of: #"^(?:please|can you|could you)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
        if let update = briefing(request) { return update }
        if let one = single(request) { return one }

        // "Put Safari on the left and Notes on the right": the second half borrows the first verb.
        let parts = request.replacingOccurrences(of: #",?\s+(?:and then|then|and)\s+|,\s+"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive])
            .split(separator: "\u{1}").map(String.init)
        guard parts.count > 1, parts.count <= 5 else { return nil }
        let verb = request.prefix { $0 != " " }
        let steps = parts.compactMap { single($0) ?? single("\(verb) \($0)") }
        return steps.count == parts.count ? .several(joined(steps)) : nil
    }

    private static func briefing(_ request: String) -> Command? {
        let said = request.lowercased().replacingOccurrences(of: "’", with: "'").filter { $0 != "," && $0 != "." }
        let phrases = #"wake up.*|.*dadd(?:y|y's|ies) home.*|good (?:morning|afternoon|evening)|(?:give me |what's )?(?:an |my |the |a )?(?:update|briefing|rundown|status|status update|status report)(?: on .*| for .*| of .*)?|brief me|(?:what's|what is|what has|what's been) (?:happening|going on|happened)(?: today)?|what happened today|what did i (?:do|miss)(?: today)?|how (?:was|is) my day.*|how's my day.*|catch me up"#
        guard said.range(of: "^(?:\(phrases))$", options: .regularExpression) != nil else { return nil }
        return .briefing(home: said.contains("home"))
    }

    /// In "open Safari and put it on the left", "it" is Safari.
    private static func joined(_ steps: [Command]) -> [Command] {
        var last: String?
        return steps.map { step in
            switch step {
            case .open(let app): last = app
            case .window(let place, nil): return .window(place, app: last)
            case .window(_, let app?): last = app
            default: break
            }
            return step
        }
    }

    private static let fixed: [String: Command] = [
        "open my notes": .notes, "show my notes": .notes, // "open Notes" is Apple's app
        "open dashboard": .dashboard, "open the dashboard": .dashboard, "show dashboard": .dashboard, "show the dashboard": .dashboard,
        "select all": .press(.selectAll), "select everything": .press(.selectAll),
        "copy": .press(.copy), "copy that": .press(.copy), "copy this": .press(.copy),
        "paste": .press(.paste), "paste that": .press(.paste), "cut": .press(.cut), "cut that": .press(.cut),
        "undo": .press(.undo), "undo that": .press(.undo), "redo": .press(.redo), "redo that": .press(.redo),
        "new tab": .press(.newTab), "open a new tab": .press(.newTab), "close tab": .press(.closeTab), "close this tab": .press(.closeTab),
        "volume up": .media(.louder), "turn it up": .media(.louder), "louder": .media(.louder),
        "volume down": .media(.quieter), "turn it down": .media(.quieter), "quieter": .media(.quieter),
        "mute": .media(.mute), "unmute": .media(.mute),
        "play": .media(.playPause), "pause": .media(.playPause), "play music": .media(.playPause), "pause music": .media(.playPause),
        "next": .media(.next), "next song": .media(.next), "next track": .media(.next), "skip": .media(.next),
        "previous song": .media(.previous), "previous track": .media(.previous),
        "scroll up": .scroll(.up), "scroll down": .scroll(.down), "page up": .scroll(.up), "page down": .scroll(.down),
        "scroll to the top": .scroll(.top), "go to the top": .scroll(.top), "scroll to the bottom": .scroll(.bottom), "go to the bottom": .scroll(.bottom),
    ]

    private static func single(_ request: String) -> Command? {
        if let command = fixed[request.lowercased()] { return command }
        if let window = window(request) { return window }

        func after(_ pattern: String) -> String? {
            guard let r = request.range(of: "^(?:\(pattern))\\s+", options: [.regularExpression, .caseInsensitive]) else { return nil }
            let rest = String(request[r.upperBound...])
            return rest.isEmpty ? nil : rest
        }
        if let name = after("run my|run the|run") {
            return .shortcut(name.replacingOccurrences(of: #"\s+shortcut$"#, with: "", options: [.regularExpression, .caseInsensitive]))
        }
        if let name = after("click on|click the|click|press the|press") {
            return .click(name.replacingOccurrences(of: #"\s+(?:button|link|tab)$"#, with: "", options: [.regularExpression, .caseInsensitive]))
        }
        if let query = after("search for|search the web for|google|look up") { return .search(query) }
        if let app = after("open|launch|switch to|start") {
            // "Open Safari and Notes" is two things, not an app with a long name.
            return app.range(of: #"\s(?:and|then)\s"#, options: [.regularExpression, .caseInsensitive]) == nil ? .open(app) : nil
        }
        if after("make|rewrite|reword|shorten|translate|fix|correct|summari[sz]e|simplify|turn|expand|polish|format|tidy") != nil {
            return .rewrite(request)
        }
        return nil
    }

    private static let places: [(words: String, place: Place)] = [
        (#"top[\s-]+left"#, .topLeft), (#"top[\s-]+right"#, .topRight), (#"bottom[\s-]+left"#, .bottomLeft), (#"bottom[\s-]+right"#, .bottomRight),
        ("left", .left), ("right", .right), ("top", .top), ("bottom", .bottom), ("middle|centre|center", .centre),
        (#"(?:other|next|second)\s+(?:screen|display|monitor)"#, .nextScreen),
    ]

    /// "Move Safari to the left", "put this on my other screen", "make this window bigger".
    private static func window(_ request: String) -> Command? {
        func match(_ pattern: String) -> [String?]? {
            guard let regex = try? NSRegularExpression(pattern: "^\(pattern)$", options: .caseInsensitive),
                  let m = regex.firstMatch(in: request, range: NSRange(request.startIndex..., in: request)) else { return nil }
            return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: request).map { String(request[$0]) } }
        }
        func app(_ name: String?) -> String? {
            let name = name?.replacingOccurrences(of: #"^(?:the|my)\s+|\s+window$"#, with: "", options: [.regularExpression, .caseInsensitive]) ?? ""
            return ["", "it", "this", "that", "window", "this window", "the window"].contains(name.lowercased()) ? nil : name
        }
        // More than one thing at once is split up first.
        guard request.range(of: #"\s(?:and|then)\s|,"#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        for (words, place) in places {
            if let found = match(#"(?:put|move|send|snap|drag)\s+(.+?)\s+(?:(?:on|to|in|into|onto|at)\s+)?(?:the\s+|my\s+)?(?:\#(words))(?:\s+(?:side|half|corner))?(?:\s+of\s+(?:the|my)\s+screen)?"#) {
                return .window(place, app: app(found[0]))
            }
        }
        if let found = match(#"make\s+(this|it|that|this window|the window|.+? window)\s+(bigger|larger|smaller|full screen|fullscreen|fill the screen)"#) {
            let place: Place = switch found[1]!.lowercased() { case "bigger", "larger": .bigger; case "smaller": .smaller; default: .full }
            return .window(place, app: app(found[0]))
        }
        if let found = match(#"(?:maximi[sz]e|full\s?screen)(?:\s+(.+))?"#) { return .window(.full, app: app(found[0])) }
        if let found = match(#"minimi[sz]e(?:\s+(.+))?"#) { return .window(.away, app: app(found[0])) }
        if let found = match(#"cent(?:re|er)(?:\s+(.+))?"#) { return .window(.centre, app: app(found[0])) }
        return nil
    }
}

enum AppFinder {
    /// Exact name first, then a name that starts with or contains what was said.
    static func best(_ said: String, in names: [String]) -> String? {
        func plain(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        let trimmed = said.replacingOccurrences(of: #"^(?:the|my)\s+|\s+app$"#, with: "", options: [.regularExpression, .caseInsensitive])
        let want = plain(trimmed)
        guard !want.isEmpty else { return nil }
        if let exact = names.first(where: { plain($0) == want }) { return exact }
        guard want.count >= 3 else { return nil }
        let shortest = names.sorted { $0.count < $1.count }
        return shortest.first { plain($0).hasPrefix(want) }
            ?? shortest.first { $0.lowercased().split(separator: " ").contains { plain(String($0)) == want } }
            ?? shortest.first { plain($0).count >= 4 && want.hasPrefix(plain($0)) }
    }

    static func find(_ said: String) -> URL? {
        let folders = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                       "/System/Library/CoreServices/Applications", NSHomeDirectory() + "/Applications"]
        var apps: [String: URL] = ["Finder": URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")]
        for folder in folders {
            for item in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where item.hasSuffix(".app") {
                let name = String(item.dropLast(4))
                if apps[name] == nil { apps[name] = URL(fileURLWithPath: folder + "/" + item) }
            }
        }
        if let safari = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") { apps["Safari"] = safari }
        return best(said, in: Array(apps.keys)).flatMap { apps[$0] }
    }
}

@MainActor
enum CommandRunner {
    /// `target` is the app in front when the command was given. Returns a message to show if it couldn't be done.
    static func run(_ command: Command, target: NSRunningApplication?) async -> String? {
        switch command {
        case .several(let steps):
            for step in steps { if let problem = await run(step, target: target) { return problem } }
        case .open(let name):
            if case .failure(let problem) = await open(name) { return problem.text }
        case .window(let place, let name):
            var app = target
            if let name {
                switch await open(name) {
                case .success(let opened): app = opened
                case .failure(let problem): return problem.text
                }
            }
            guard let app, await Windows.move(app, to: place) else {
                return place == .nextScreen && NSScreen.screens.count < 2 ? "There’s only one screen" : "That window can’t be moved"
            }
        case .click(let name):
            guard let target, await Windows.press(name, in: target) else { return "Couldn’t find “\(name)”" }
        case .scroll(let way):
            let amount: Int32 = switch way { case .up: 600; case .down: -600; case .top: 100_000; case .bottom: -100_000 }
            let source = CGEventSource(stateID: .privateState)
            // In ten small steps, so it glides.
            for _ in 0..<10 {
                CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: amount / 10, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
                try? await Task.sleep(for: .milliseconds(12))
            }
        case .search(let query):
            var address = URLComponents(string: "https://www.google.com/search")!
            address.queryItems = [URLQueryItem(name: "q", value: query)]
            NSWorkspace.shared.open(address.url!)
        case .shortcut(let name):
            var address = URLComponents(string: "shortcuts://run-shortcut")!
            address.queryItems = [URLQueryItem(name: "name", value: name)]
            guard NSWorkspace.shared.open(address.url!) else { return "Couldn’t open Shortcuts" }
        case .press(let key):
            switch key {
            case .selectAll: Paster.press(key: 0, flags: .maskCommand)
            case .copy: Paster.press(key: 8, flags: .maskCommand)
            case .paste: Paster.press(key: 9, flags: .maskCommand)
            case .cut: Paster.press(key: 7, flags: .maskCommand)
            case .undo: Paster.press(key: 6, flags: .maskCommand)
            case .redo: Paster.press(key: 6, flags: [.maskCommand, .maskShift])
            case .newTab: Paster.press(key: 17, flags: .maskCommand)
            case .closeTab: Paster.press(key: 13, flags: .maskCommand)
            }
        case .media(let media):
            for state in [0xA, 0xB] { // key down, key up
                NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)),
                                   timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                   data1: (media.rawValue << 16) | (state << 8), data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
            }
        case .notes, .dashboard, .rewrite, .briefing, .ask:
            return "Say that one by itself"
        }
        return nil
    }

    private struct Problem: Error { let text: String }

    private static func open(_ name: String) async -> Result<NSRunningApplication, Problem> {
        guard let app = AppFinder.find(name) else { return .failure(Problem(text: "Couldn’t find \(name)")) }
        do { return .success(try await NSWorkspace.shared.openApplication(at: app, configuration: .init())) } catch {
            return .failure(Problem(text: "Couldn’t open \(name)"))
        }
    }
}
