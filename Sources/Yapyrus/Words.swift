import Foundation
import Observation

/// Things you say, and what Yapyrus should type instead: a name's spelling, or a whole address.
@MainActor @Observable
final class Words {
    struct Entry: Codable, Identifiable, Equatable {
        var id = UUID()
        var say: String
        var type: String
    }

    private(set) var entries: [Entry] = []
    @ObservationIgnored private let file: URL

    init(file: URL = .applicationSupportDirectory.appending(path: "Yapyrus/words.json")) {
        self.file = file
        if let data = try? Data(contentsOf: file) { entries = (try? JSONDecoder().decode([Entry].self, from: data)) ?? [] }
    }

    /// Adding a phrase that's already there replaces it.
    func add(say: String, type: String) {
        let say = say.trimmingCharacters(in: .whitespacesAndNewlines)
        guard say.contains(where: \.isLetter) || say.contains(where: \.isNumber), !type.isEmpty else { return }
        entries.removeAll { $0.say.lowercased() == say.lowercased() }
        entries.insert(Entry(say: say, type: type), at: 0)
        save()
    }

    func remove(_ entry: Entry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func apply(to text: String) -> String { Self.apply(entries, to: text) }

    nonisolated static func apply(_ entries: [Entry], to text: String) -> String {
        func parts(_ s: String) -> [String] {
            s.lowercased().split { !($0.isLetter || $0.isNumber || $0 == "'" || $0 == "’") }.map(String.init)
        }
        let known = entries.map { (parts: parts($0.say), type: $0.type) }.filter { !$0.parts.isEmpty }
            .sorted { $0.parts.count > $1.parts.count }
        guard !known.isEmpty else { return text }

        // Said by itself, a phrase becomes exactly what was saved, without the full stop speech adds.
        if let whole = known.first(where: { $0.parts == parts(text) }) { return whole.type }

        let pattern = known.map { $0.parts.map(NSRegularExpression.escapedPattern).joined(separator: #"[\s,.-]+"#) }
            .map { "(\($0))" }.joined(separator: "|")
        guard let regex = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:"# + pattern + #")(?![\p{L}\p{N}])"#,
                                                   options: .caseInsensitive) else { return text }
        // One pass, so what is typed is never replaced again.
        var out = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let i = known.indices.first(where: { match.range(at: $0 + 1).location != NSNotFound }),
                  let range = Range(match.range, in: out) else { continue }
            out.replaceSubrange(range, with: known[i].type)
        }
        return out
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(entries).write(to: file, options: .atomic)
    }
}
