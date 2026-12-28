import FluidAudio
import Foundation

/// Turns sound into text on this Mac with Parakeet Ultra.
actor Transcriber {
    private var loading: Task<AsrManager, Error>?

    /// Loads Murmur's own copy of the model. Murmur has no internet access, so it never downloads anything.
    @discardableResult
    func prepare() async throws -> AsrManager {
        if let loading { return try await loading.value }
        let task = Task {
            let models = try AsrModels.loadLocal(from: try Self.modelFolder(), version: .ultra)
            let manager = AsrManager()
            try await manager.loadModels(models)
            // One silent run, so the first real dictation is as quick as the rest.
            var state = TdtDecoderState.make()
            _ = try? await manager.transcribe([Float](repeating: 0, count: 24_000), decoderState: &state)
            return manager
        }
        loading = task
        do { return try await task.value } catch { loading = nil; throw error }
    }

    /// First run copies the model FluidVoice downloaded. The copy shares its disk space with the original.
    private static func modelFolder() throws -> URL {
        let files = FileManager.default
        let own = URL.applicationSupportDirectory.appending(path: "Murmur/parakeet-ultra")
        if files.fileExists(atPath: own.path) { return own }
        let partial = own.appendingPathExtension("partial")
        try? files.removeItem(at: partial)
        try files.createDirectory(at: own.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.copyItem(at: AsrModels.defaultCacheDirectory(for: .ultra), to: partial)
        try files.moveItem(at: partial, to: own)
        return own
    }

    /// Pass the same `reuse` for every look at one recording. Finished stretches aren't worked out twice.
    func transcribe(_ samples: [Float], reuse: BatchWindowReuseContext? = nil) async throws -> String {
        let manager = try await prepare()
        // Very short clips are padded with silence to reach the model's minimum length.
        let padded = samples.count < 24_000 ? samples + [Float](repeating: 0, count: 24_000 - samples.count) : samples
        var state = TdtDecoderState.make()
        let result = try await manager.transcribe(padded, decoderState: &state, reuse: reuse)
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
