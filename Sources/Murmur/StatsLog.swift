import Foundation

/// One line per dictation, for the dashboard. Counts only: the words themselves are not saved.
struct DictationRecord: Codable, Equatable {
    var date: Date
    var words: Int
    var seconds: Double
    var appID: String?
    var appName: String?
}

enum StatsLog {
    static var file: URL {
        URL.applicationSupportDirectory.appending(path: "Murmur/dictations.jsonl")
    }

    static func wordCount(_ text: String) -> Int {
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in count += 1 }
        return count
    }

    static func read(from file: URL = StatsLog.file) -> [DictationRecord] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return data.split(separator: UInt8(ascii: "\n")).compactMap { try? decoder.decode(DictationRecord.self, from: Data($0)) }
    }

    static func add(_ record: DictationRecord, to file: URL = StatsLog.file) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let line = try encoder.encode(record) + Data("\n".utf8)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) { try Data().write(to: file) }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }
}
