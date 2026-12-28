import FluidAudio
import Foundation

enum SpeechModel: String, CaseIterable {
    case english, languages

    static let setting = "speechModel"
    /// Falls back to English if the chosen one has been deleted.
    static var chosen: SpeechModel {
        let wanted = UserDefaults.standard.string(forKey: setting).flatMap(Self.init) ?? .english
        return wanted.folder == nil ? .english : wanted
    }

    var name: String { self == .english ? "English" : "25 languages" }
    var version: AsrModelVersion { self == .english ? .v2 : .ultra }
    private var ownName: String { self == .english ? "parakeet-v2" : "parakeet-ultra" }
    private var sharedName: String { self == .english ? "parakeet-tdt-0.6b-v2-coreml" : "parakeet-ultra" }

    /// Inside the app, in Yapyrus's folder, or already downloaded by FluidVoice or Spokenly.
    var folder: URL? {
        let support = URL.applicationSupportDirectory
        let places = [Bundle.main.url(forResource: ownName, withExtension: nil), support.appending(path: "Yapyrus/\(ownName)"),
                      support.appending(path: "FluidAudio/Models/\(sharedName)")]
        return places.compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0.appending(path: "Encoder.mlmodelc/coremldata.bin").path) }
    }
}

actor Transcriber {
    private var loaded: (model: SpeechModel, manager: Task<AsrManager, Error>)?

    /// Loads the chosen model, or swaps to it if the choice has changed. Nothing is ever downloaded.
    @discardableResult
    func prepare() async throws -> AsrManager {
        let model = SpeechModel.chosen
        if let loaded, loaded.model == model { return try await loaded.manager.value }
        let task = Task {
            guard let folder = model.folder else { throw CocoaError(.fileNoSuchFile) }
            let manager = AsrManager()
            try await manager.loadModels(AsrModels.loadLocal(from: folder, version: model.version))
            // One silent run, so the first real dictation is as quick as the rest.
            var state = TdtDecoderState.make()
            _ = try? await manager.transcribe([Float](repeating: 0, count: 24_000), decoderState: &state)
            return manager
        }
        loaded = (model, task)
        do { return try await task.value } catch { loaded = nil; throw error }
    }

    /// Pass the same `reuse` for every look at one recording. Finished stretches aren't worked out twice.
    func transcribe(_ samples: [Float], reuse: BatchWindowReuseContext? = nil,
                    progress: (@Sendable (Double) -> Void)? = nil) async throws -> String {
        let manager = try await prepare()
        if let progress {
            let updates = await manager.transcriptionProgressStream
            Task { do { for try await fraction in updates { progress(fraction) } } catch {} }
        }
        // Very short clips are padded with silence to reach the model's minimum length.
        let padded = samples.count < 24_000 ? samples + [Float](repeating: 0, count: 24_000 - samples.count) : samples
        var state = TdtDecoderState.make()
        let result = try await manager.transcribe(padded, decoderState: &state, reuse: reuse)
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
