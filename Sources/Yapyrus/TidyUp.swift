import Foundation
import NaturalLanguage

/// Removes hesitations, stumbles and simple corrections. It only ever takes words away, so it
/// can't invent anything or change what was meant. English only: "um" is a real word elsewhere.
enum TidyUp {
    static let setting = "tidyUp"
    static var isOn: Bool { UserDefaults.standard.object(forKey: setting) as? Bool ?? true }

    static func apply(_ text: String) -> String {
        guard isEnglish(text) else { return text }
        return clean(text)
    }

    static func isEnglish(_ text: String) -> Bool {
        guard text.split(separator: " ").count >= 4 else {
            // Too short to tell the language, so go by the Mac's own.
            return Locale.preferredLanguages.first?.hasPrefix("en") ?? true
        }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return recognizer.dominantLanguage == .english
    }

    static func clean(_ text: String) -> String {
        var s = text
        // "Um, so" and "I, uh, think". A comma that belonged to the filler goes with it.
        s = replace(s, #"(?i),\s+(?:um+|uh+|uhm+|erm+|hmm+)(?:,|(?=[.!?]|$))"#, "")
        s = replace(s, #"(?i)(?:(?<=^)|(?<=[\s,.!?]))(?:um+|uh+|uhm+|erm+|hmm+)(?:[,.…]+(?=\s|$)|(?=\s|$|[!?]))\s*"#, "")
        s = replace(s, #",\s*(?=[,.!?])"#, "")
        s = corrections(s)
        s = stumbles(s)
        s = replace(s, #"\s+([,.!?])"#, "$1")
        s = replace(s, #"([.!?])(?:\s*[.,])+(?=\s|$)"#, "$1")
        s = replace(s, #"\s{2,}"#, " ")
        s = s.trimmingCharacters(in: .whitespaces)
        s = replace(s, #"^[,.]\s*"#, "")
        return capitalised(s)
    }

    /// "Meet at 2, actually 3" becomes "Meet at 3", but only when both sides are the same kind of thing.
    private static func corrections(_ text: String) -> String {
        let cue = #",?\s+(?:no,?\s+wait|actually|sorry|I mean|or rather|no)[,]?\s+(?:at\s+|on\s+|in\s+)?"#
        let number = #"(?:\d+(?:[:.]\d+)?\s?(?:am|pm)?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)"#
        let day = #"(?:mon|tues|wednes|thurs|fri|satur|sun)day|today|tomorrow|tonight"#
        let month = #"january|february|march|april|may|june|july|august|september|october|november|december"#
        return [number, "(?:\(day))", "(?:\(month))"].reduce(text) {
            replace($0, "(?i)\\b\($1)\(cue)(\($1))\\b", "$1")
        }
    }

    private static let meantTwice: Set<String> = ["that", "had", "very", "really", "so", "no", "yes", "bye", "ha", "far",
                                                  "much", "many", "never", "more", "again", "there", "knock", "yeah", "okay"]

    /// "I want to I want to go" becomes "I want to go".
    private static func stumbles(_ text: String) -> String {
        var words = text.split(separator: " ").map(String.init)
        func bare(_ w: String) -> String { w.lowercased().trimmingCharacters(in: .punctuationCharacters) }
        for size in [4, 3, 2, 1] {
            var i = 0
            while i + size * 2 <= words.count {
                let first = words[i..<(i + size)], second = words[(i + size)..<(i + size * 2)]
                let same = zip(first, second).allSatisfy { !bare($0).isEmpty && bare($0) == bare($1) }
                // A full stop between them means it was said on purpose; so do numbers.
                let deliberate = first.contains { $0.last.map(".!?".contains) ?? false }
                    || first.allSatisfy { $0.contains(where: \.isNumber) }
                    || (size == 1 && meantTwice.contains(bare(first.first!)))
                    || (size > 1 && Set(first.map(bare)).count == 1)
                if same, !deliberate {
                    let capital = first.first!.first!.isUppercase
                    words.removeSubrange(i..<(i + size))
                    if capital { words[i] = words[i].prefix(1).uppercased() + words[i].dropFirst() }
                } else { i += 1 }
            }
        }
        return words.joined(separator: " ")
    }

    private static func capitalised(_ text: String) -> String {
        var out = ""
        var start = true
        var previous: Character = " "
        for c in text {
            if start, c.isLetter { out += c.uppercased(); start = false } else {
                if c.isNumber { start = false }
                if c == " ", ".!?".contains(previous) { start = true }
                out.append(c)
            }
            previous = c
        }
        return out
    }

    private static func replace(_ text: String, _ pattern: String, _ with: String) -> String {
        text.replacingOccurrences(of: pattern, with: with, options: .regularExpression)
    }
}
