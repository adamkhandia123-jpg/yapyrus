import Foundation
import Observation

/// The words from recent dictations. They live only in memory, never on disk, and are deleted
/// after 20 minutes or when Murmur quits. Audio is never kept.
@MainActor @Observable
final class History {
    struct Entry: Identifiable, Equatable {
        let id = UUID()
        let date: Date
        let text: String
        let appID: String?
        let appName: String?
    }

    static let lifetime: TimeInterval = 20 * 60

    /// Newest first.
    private(set) var entries: [Entry] = []
    @ObservationIgnored private var cleanup: Task<Void, Never>?

    func add(_ text: String, appID: String?, appName: String?, at date: Date = .now) {
        entries.insert(Entry(date: date, text: text, appID: appID, appName: appName), at: 0)
        scheduleCleanup()
    }

    func remove(_ entry: Entry) { entries.removeAll { $0.id == entry.id } }
    func clear() { entries = [] }

    func deleteExpired(now: Date = .now) {
        let kept = entries.filter { now.timeIntervalSince($0.date) < Self.lifetime }
        if kept.count != entries.count { entries = kept }
    }

    private func scheduleCleanup() {
        guard cleanup == nil else { return }
        cleanup = Task { [weak self] in
            while let oldest = self?.entries.last {
                let wait = max(1, oldest.date.addingTimeInterval(Self.lifetime).timeIntervalSinceNow)
                try? await Task.sleep(for: .seconds(wait)) // keeps counting while the Mac sleeps
                self?.deleteExpired()
            }
            self?.cleanup = nil
        }
    }
}
