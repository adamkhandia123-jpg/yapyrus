import AVFoundation

enum RecorderError: Error { case noMicrophone }

/// Records the default microphone into memory as 16 kHz mono, the format the model wants.
/// Nothing is written to disk.
final class Recorder: @unchecked Sendable {
    static let sampleRate = SoundConverter.rate

    private let queue = DispatchQueue(label: "yapyrus.recorder")
    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var observer: NSObjectProtocol?
    private var samples: [Float] = []
    private var latestLevel: Float = 0
    private var session = 0

    var level: Float { lock.withLock { latestLevel } }

    func soFar() -> [Float] { lock.withLock { samples } }

    func start(session: Int = 0) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            queue.async {
                self.session = session
                self.lock.withLock { self.samples = []; self.latestLevel = 0 }
                done.resume(with: Result { try self.startEngine() })
            }
        }
    }

    /// Does nothing if a newer recording has started since, so a late stop can't cut it off.
    func stop(session: Int = 0) async -> [Float] {
        await withCheckedContinuation { done in
            queue.async {
                guard self.session == session else { done.resume(returning: []); return }
                self.stopEngine()
                done.resume(returning: self.lock.withLock {
                    defer { self.samples = [] }
                    return self.samples
                })
            }
        }
    }

    private func startEngine() throws {
        stopEngine()
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              let converter = SoundConverter(from: format) else { throw RecorderError.noMicrophone }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.append(converter.convert(buffer))
        }
        engine.prepare()
        do { try engine.start() } catch { input.removeTap(onBus: 0); throw error }
        self.engine = engine
        // Plugging in or removing a headset stops the engine; carry on with the new microphone.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
                guard let self else { return }
                self.queue.async { if self.engine != nil { try? self.startEngine() } }
            }
    }

    private func stopEngine() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    private func append(_ chunk: [Float]) {
        guard !chunk.isEmpty else { return }
        let rms = sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count))
        let decibels = 20 * log10(max(rms, 1e-6))
        lock.withLock {
            samples.append(contentsOf: chunk)
            latestLevel = min(max((decibels + 55) / 40, 0), 1)
        }
    }
}
