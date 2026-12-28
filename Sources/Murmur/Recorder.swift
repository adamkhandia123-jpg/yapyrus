import AVFoundation

enum RecorderError: Error { case noMicrophone }

/// Records the default microphone into memory as 16 kHz mono, the format the model wants.
/// Nothing is written to disk.
final class Recorder: @unchecked Sendable {
    static let sampleRate = 16_000.0

    private let queue = DispatchQueue(label: "murmur.recorder")
    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var observer: NSObjectProtocol?
    private var samples: [Float] = []
    private var latestLevel: Float = 0

    /// Loudness of the most recent sound, 0...1.
    var level: Float { lock.withLock { latestLevel } }

    /// Everything recorded so far, while recording carries on.
    func soFar() -> [Float] { lock.withLock { samples } }

    func start() async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            queue.async {
                self.lock.withLock { self.samples = []; self.latestLevel = 0 }
                done.resume(with: Result { try self.startEngine() })
            }
        }
    }

    func stop() async -> [Float] {
        await withCheckedContinuation { done in
            queue.async {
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
              let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate,
                                         channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: format, to: target) else { throw RecorderError.noMicrophone }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.append(buffer, converter: converter, target: target)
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

    private func append(_ buffer: AVAudioPCMBuffer, converter: AVAudioConverter, target: AVAudioFormat) {
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / buffer.format.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
        var used = false
        converter.convert(to: out, error: nil) { _, status in
            if used { status.pointee = .noDataNow; return nil }
            used = true
            status.pointee = .haveData
            return buffer
        }
        guard out.frameLength > 0, let data = out.floatChannelData?[0] else { return }
        let chunk = Array(UnsafeBufferPointer(start: data, count: Int(out.frameLength)))
        let rms = sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count))
        let decibels = 20 * log10(max(rms, 1e-6))
        lock.withLock {
            samples.append(contentsOf: chunk)
            latestLevel = min(max((decibels + 55) / 40, 0), 1)
        }
    }
}
