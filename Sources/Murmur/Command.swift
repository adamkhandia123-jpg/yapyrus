import AppKit

/// Something said to Murmur itself, such as "Murmur, open Safari".
enum Command: Equatable {
    case open(String)
    case search(String)
    case notes, dashboard
    case press(Key)
    case media(Media)
    case rewrite(String)

    enum Key: Equatable { case selectAll, copy, paste, cut, undo, redo }
    enum Media: Int, Equatable { case louder = 0, quieter = 1, mute = 7, playPause = 16, next = 17, previous = 18 }

    static let setting = "voiceCommands"
    static var isOn: Bool { UserDefaults.standard.object(forKey: setting) as? Bool ?? true }

    static func isAddressed(_ text: String) -> Bool { request(in: text)?.exact == true }

    /// The model sometimes hears "Murmur" as one of these.
    private static let nearMisses = "murmer|mermer|merma|memor|moma|muma|mama|memo|mona|memorial|member|remember"

    private static func request(in text: String) -> (said: String, name: String, exact: Bool)? {
        let opening = #"^(?:(?:hey|ok|okay|a|him)[,\s]+)?(murmur|\#(nearMisses))[,.!:]?\s+(.+)$"#
        guard let regex = try? NSRegularExpression(pattern: opening, options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let name = Range(match.range(at: 1), in: text), let rest = Range(match.range(at: 2), in: text) else { return nil }
        let heard = text[name].lowercased()
        return (text[rest].trimmingCharacters(in: CharacterSet(charactersIn: " .!?,")), heard, heard == "murmur")
    }

    /// Anything not recognised returns nil and is typed as normal, so talking about a murmur is safe.
    /// After a near miss, only a request that clearly fits is accepted.
    static func parse(_ text: String, appExists: (String) -> Bool = { AppFinder.find($0) != nil }) -> Command? {
        guard let (said, name, exact) = request(in: text), let command = command(for: said) else { return nil }
        if exact { return command }
        switch command {
        case .open(let app): return appExists(app) ? command : nil
        case .rewrite(let request):
            let clear = request.range(of: #"^(?:please\s+)?\w+\s+(?:this|that|it)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
            return clear && name != "remember" ? command : nil
        case .search: return name == "remember" ? nil : command
        default: return command
        }
    }

    private static func command(for said: String) -> Command? {
        let request = said.replacingOccurrences(of: #"^(?:please|can you|could you)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
        let lower = request.lowercased()

        let fixed: [String: Command] = [
            "open notes": .notes, "open my notes": .notes, "show notes": .notes, "show my notes": .notes,
            "open dashboard": .dashboard, "open the dashboard": .dashboard, "show dashboard": .dashboard, "show the dashboard": .dashboard,
            "select all": .press(.selectAll), "select everything": .press(.selectAll),
            "copy": .press(.copy), "copy that": .press(.copy), "copy this": .press(.copy),
            "paste": .press(.paste), "paste that": .press(.paste), "cut": .press(.cut), "cut that": .press(.cut),
            "undo": .press(.undo), "undo that": .press(.undo), "redo": .press(.redo), "redo that": .press(.redo),
            "volume up": .media(.louder), "turn it up": .media(.louder), "louder": .media(.louder),
            "volume down": .media(.quieter), "turn it down": .media(.quieter), "quieter": .media(.quieter),
            "mute": .media(.mute), "unmute": .media(.mute),
            "play": .media(.playPause), "pause": .media(.playPause), "play music": .media(.playPause), "pause music": .media(.playPause),
            "next": .media(.next), "next song": .media(.next), "next track": .media(.next), "skip": .media(.next),
            "previous song": .media(.previous), "previous track": .media(.previous),
        ]
        if let command = fixed[lower] { return command }

        func after(_ pattern: String) -> String? {
            guard let r = request.range(of: "^(?:\(pattern))\\s+", options: [.regularExpression, .caseInsensitive]) else { return nil }
            let rest = String(request[r.upperBound...])
            return rest.isEmpty ? nil : rest
        }
        if let app = after("open|launch|switch to|start") { return .open(app) }
        if let query = after("search for|search the web for|google|look up") { return .search(query) }
        if after("make|rewrite|reword|shorten|translate|fix|correct|summari[sz]e|simplify|turn|expand|polish|format|tidy") != nil {
            return .rewrite(request)
        }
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
    /// Returns a message to show if it couldn't be done.
    static func run(_ command: Command) async -> String? {
        switch command {
        case .open(let name):
            guard let app = AppFinder.find(name) else { return "Couldn’t find \(name)" }
            do { _ = try await NSWorkspace.shared.openApplication(at: app, configuration: .init()) } catch { return "Couldn’t open \(name)" }
        case .search(let query):
            var address = URLComponents(string: "https://www.google.com/search")!
            address.queryItems = [URLQueryItem(name: "q", value: query)]
            NSWorkspace.shared.open(address.url!)
        case .press(let key):
            switch key {
            case .selectAll: Paster.press(key: 0, flags: .maskCommand)
            case .copy: Paster.press(key: 8, flags: .maskCommand)
            case .paste: Paster.press(key: 9, flags: .maskCommand)
            case .cut: Paster.press(key: 7, flags: .maskCommand)
            case .undo: Paster.press(key: 6, flags: .maskCommand)
            case .redo: Paster.press(key: 6, flags: [.maskCommand, .maskShift])
            }
        case .media(let media):
            for state in [0xA, 0xB] { // key down, key up
                NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)),
                                   timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                   data1: (media.rawValue << 16) | (state << 8), data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
            }
        case .notes, .dashboard, .rewrite:
            break
        }
        return nil
    }
}
