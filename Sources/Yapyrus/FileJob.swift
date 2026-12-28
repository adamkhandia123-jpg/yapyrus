import AppKit
import AVFoundation
import Observation

/// Yapyrus can't read your files. To transcribe one, it starts a second, windowless copy of itself
/// that may read only that file, writes the text back, and quits.
struct FileJob: Codable {
    struct Result: Codable { var text: String?; var problem: String? }

    var id = UUID()
    var path: String
    var created = Date.now

    static let folder = URL.applicationSupportDirectory.appending(path: "Yapyrus/jobs")
    static let waiting = folder.appending(path: "waiting.json")
    var result: URL { Self.folder.appending(path: "\(id).result") }
    var progress: URL { Self.folder.appending(path: "\(id).progress") }

    /// The helper calls this first. A job left over from earlier is ignored.
    static func claim() -> FileJob? {
        guard let data = try? Data(contentsOf: waiting) else { return nil }
        try? FileManager.default.removeItem(at: waiting)
        guard let job = try? JSONDecoder().decode(FileJob.self, from: data), abs(job.created.timeIntervalSinceNow) < 15 else { return nil }
        return job
    }

    func run() async {
        var out = Result()
        do {
            let samples = try await Self.sound(in: URL(fileURLWithPath: path))
            guard samples.contains(where: { abs($0) > 0.001 }) else { throw CocoaError(.fileReadCorruptFile) }
            let heard = try await Transcriber().transcribe(samples) { try? Data("\($0)".utf8).write(to: progress) }
            out.text = TidyUp.isOn ? TidyUp.apply(heard) : heard
            if heard.isEmpty { out = Result(problem: "No speech was found in that file.") }
        } catch {
            NSLog("Yapyrus: file failed: \(error)")
            out.problem = "That file couldn’t be read. Try an audio or video file such as MP3, M4A, WAV or MP4."
        }
        try? JSONEncoder().encode(out).write(to: result, options: .atomic)
    }

    static func sound(in file: URL) async throws -> [Float] {
        let asset = AVURLAsset(url: file)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw CocoaError(.fileReadUnknown) }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Recorder.sampleRate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadUnknown) }
        var samples: [Float] = []
        while let buffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let bytes = CMBlockBufferGetDataLength(block)
            var chunk = [Float](repeating: 0, count: bytes / 4)
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: chunk.count * 4, destination: &chunk)
            samples += chunk
        }
        if let error = reader.error { throw error }
        return samples
    }
}

@MainActor @Observable
final class FileTranscriber {
    enum State: Equatable {
        case idle
        case working(name: String, fraction: Double)
        case done(name: String, text: String)
        case failed(String)
    }

    private(set) var state = State.idle
    @ObservationIgnored private var helper: NSRunningApplication?
    @ObservationIgnored private var run: Task<Void, Never>?

    func reset() {
        run?.cancel()
        helper?.forceTerminate()
        helper = nil
        state = .idle
    }

    func start(_ file: URL) {
        reset()
        let name = file.lastPathComponent
        state = .working(name: name, fraction: 0)
        run = Task {
            let job = FileJob(path: file.path)
            let files = FileManager.default
            defer { for url in [job.result, job.progress, FileJob.waiting] { try? files.removeItem(at: url) } }
            do {
                try files.createDirectory(at: FileJob.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                try JSONEncoder().encode(job).write(to: FileJob.waiting, options: .atomic)
                let options = NSWorkspace.OpenConfiguration()
                options.createsNewApplicationInstance = true
                options.activates = false
                options.addsToRecentItems = false
                let app = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: options)
                guard !Task.isCancelled else { app.forceTerminate(); return }
                helper = app
                while !Task.isCancelled {
                    let ended = app.isTerminated
                    if let data = try? Data(contentsOf: job.result), let result = try? JSONDecoder().decode(FileJob.Result.self, from: data) {
                        state = result.text.map { .done(name: name, text: $0) } ?? .failed(result.problem ?? "Something went wrong.")
                        return
                    }
                    if ended { throw CocoaError(.executableLoad) }
                    if let data = try? Data(contentsOf: job.progress), let done = Double(String(decoding: data, as: UTF8.self)) {
                        state = .working(name: name, fraction: done)
                    }
                    try? await Task.sleep(for: .milliseconds(200))
                }
            } catch {
                NSLog("Yapyrus: file helper: \(error)")
                if !Task.isCancelled { state = .failed("Something went wrong. Try again.") }
            }
        }
    }
}
