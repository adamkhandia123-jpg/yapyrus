import AppIntents

/// Lets Siri and Shortcuts start Yapyrus, so Siri does the listening and Yapyrus's microphone stays off until then.
struct WakeIntent: AppIntent {
    static let title: LocalizedStringResource = "Wake Yapyrus"
    static let description = IntentDescription("Starts listening for a question or a command.")

    @MainActor func perform() async throws -> some IntentResult {
        AppDelegate.current?.wake()
        return .result()
    }
}

struct BriefingIntent: AppIntent {
    static let title: LocalizedStringResource = "Hear Today’s Update"
    static let description = IntentDescription("Tells you about your day, out loud.")

    @MainActor func perform() async throws -> some IntentResult {
        AppDelegate.current?.brief()
        return .result()
    }
}

struct NoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Say a Note"
    static let description = IntentDescription("Starts listening, and saves what you say as a note.")

    @MainActor func perform() async throws -> some IntentResult {
        AppDelegate.current?.note()
        return .result()
    }
}

struct YapyrusShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: WakeIntent(), phrases: ["Wake \(.applicationName)", "Wake up \(.applicationName)", "Ask \(.applicationName)"],
                    shortTitle: "Wake Yapyrus", systemImageName: "waveform")
        AppShortcut(intent: BriefingIntent(), phrases: ["\(.applicationName) update", "Get my \(.applicationName) update"],
                    shortTitle: "Today’s Update", systemImageName: "sun.max")
        AppShortcut(intent: NoteIntent(), phrases: ["\(.applicationName) note", "New \(.applicationName) note"],
                    shortTitle: "Say a Note", systemImageName: "note.text")
    }
}
