import Foundation
import Observation

struct Note: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date.now
    var text: String
}

/// Notes are the only words Yapyrus writes to disk, and they stay until deleted.
@MainActor @Observable
final class Notes {
    /// Newest first.
    private(set) var all: [Note] = []
    private(set) var lastDeleted: Note?

    @ObservationIgnored private let file: URL
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var undoLimit: Task<Void, Never>?

    init(file: URL = .applicationSupportDirectory.appending(path: "Yapyrus/notes.json")) {
        self.file = file
        guard let data = try? Data(contentsOf: file) else { return }
        if let saved = try? JSONDecoder().decode([Note].self, from: data) { all = saved } else {
            // Unreadable, so set it aside instead of writing over it.
            try? FileManager.default.moveItem(at: file, to: file.appendingPathExtension("damaged-\(Int(Date.now.timeIntervalSince1970))"))
        }
    }

    func add(_ text: String) {
        all.insert(Note(text: text), at: 0)
        save()
    }

    func edit(_ id: Note.ID, _ text: String) {
        guard let i = all.firstIndex(where: { $0.id == id }), all[i].text != text else { return }
        all[i].text = text
        pendingSave?.cancel()
        pendingSave = Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { save() }
        }
    }

    func delete(_ note: Note) {
        all.removeAll { $0.id == note.id }
        lastDeleted = note
        save()
        undoLimit?.cancel()
        undoLimit = Task {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { lastDeleted = nil }
        }
    }

    func undoDelete() {
        guard let note = lastDeleted else { return }
        lastDeleted = nil
        all.insert(note, at: all.firstIndex { $0.date < note.date } ?? all.count)
        save()
    }

    /// A Markdown list, ready for Obsidian, Notion or a text file.
    var markdown: String {
        all.map { "- \($0.date.formatted(.iso8601.year().month().day())): \($0.text.replacingOccurrences(of: "\n", with: "\n  "))" }.joined(separator: "\n")
    }

    func save() {
        pendingSave?.cancel()
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(all).write(to: file, options: .atomic)
        } catch { NSLog("Yapyrus: notes not saved: \(error)") }
    }
}
