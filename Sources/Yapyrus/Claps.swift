import AVFoundation
import CoreAudio

/// Finds two claps in a row. Plain logic, fed with sound at 16,000 samples a second.
struct ClapDetector {
    private static let frame = 128 // 8 milliseconds
    private static let second = 16_000.0

    private var spare: [Float] = []
    private var now = 0.0
    private var background: Float = 0.004
    private var recent = [Float](repeating: 0, count: 4)
    private var candidate: (time: Double, peak: Float)?
    private var claps: [(time: Double, peak: Float)] = []
    private var restUntil = 0.0

    /// True once, about a third of a second after the second clap, if there wasn't a third.
    mutating func hear(_ samples: [Float]) -> Bool {
        spare += samples
        var heard = false
        var start = 0
        while spare.count - start >= Self.frame {
            if step(spare[start..<(start + Self.frame)]) { heard = true }
            start += Self.frame
        }
        spare.removeFirst(start)
        return heard
    }

    private mutating func step(_ frame: ArraySlice<Float>) -> Bool {
        now += Double(Self.frame) / Self.second
        var energy: Float = 0, change: Float = 0, last = frame.first ?? 0
        for sample in frame {
            energy += sample * sample
            change += (sample - last) * (sample - last)
            last = sample
        }
        let loudness = (energy / Float(Self.frame)).squareRoot()
        defer {
            recent = recent.dropFirst() + [loudness]
            background += (loudness - background) * (loudness > background ? 0.01 : 0.05)
        }

        if let found = candidate {
            candidate?.peak = max(found.peak, loudness)
            let age = now - found.time
            // Speech and music carry on. A clap is nearly gone in a tenth of a second.
            if age > 0.1 {
                candidate = nil
                if loudness < found.peak * 0.16 { add((found.time, found.peak)) } else { claps = [] }
            }
        } else if loudness > max(0.05, background * 9), loudness > (recent.max() ?? 0) * 3.2, change > energy * 0.22 {
            candidate = (now, loudness) // sudden, much louder than the room, and crackly rather than a hum
        } else if let previous = claps.last, now - previous.time > 0.12, loudness > previous.peak * 0.3 {
            claps = [] // something else is going on between them
        }

        if claps.count == 2, candidate == nil, now - claps[1].time > 0.4 {
            claps = []
            restUntil = now + 1.5
            return true
        }
        if let previous = claps.last, now - previous.time > 0.8 { claps = [] }
        return false
    }

    private mutating func add(_ clap: (time: Double, peak: Float)) {
        guard clap.time > restUntil else { return }
        if claps.count >= 2 { // applause
            claps = []
            restUntil = clap.time + 1
            return
        }
        if let first = claps.last {
            let gap = clap.time - first.time
            guard gap > 0.14, gap < 0.75, max(clap.peak, first.peak) < min(clap.peak, first.peak) * 5 else { claps = [clap]; return }
        }
        claps.append(clap)
    }
}

/// Listens for claps only, when the person has switched that on. Each scrap of sound is checked and thrown away.
final class ClapListener: @unchecked Sendable {
    static let setting = "wakeOnClaps"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: setting) }

    var onClaps: @MainActor () -> Void = {}
    private let queue = DispatchQueue(label: "yapyrus.claps")
    private var engine: AVAudioEngine?

    func start() { queue.async { if self.engine == nil { self.open() } } }

    func stop() {
        queue.async {
            self.engine?.inputNode.removeTap(onBus: 0)
            self.engine?.stop()
            self.engine = nil
        }
    }

    private func open() {
        let engine = AVAudioEngine()
        // The Mac's own microphone, because keeping a headset's on would spoil the sound of music.
        guard var device = Self.builtInMicrophone(), let unit = engine.inputNode.audioUnit,
              AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device,
                                   UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr else { return }
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, let converter = SoundConverter(from: format) else { return }
        var detector = ClapDetector()
        engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard detector.hear(converter.convert(buffer)), let self else { return }
            Task { @MainActor in self.onClaps() }
        }
        do { try engine.start() } catch { return }
        self.engine = engine
    }

    private static func builtInMicrophone() -> AudioDeviceID? {
        func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        }
        var list = address(kAudioHardwarePropertyDevices), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &list, 0, nil, &size) == noErr else { return nil }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &list, 0, nil, &size, &devices) == noErr else { return nil }
        return devices.first { device in
            var kind: UInt32 = 0, kindSize = UInt32(MemoryLayout<UInt32>.size), transport = address(kAudioDevicePropertyTransportType)
            guard AudioObjectGetPropertyData(device, &transport, 0, nil, &kindSize, &kind) == noErr, kind == kAudioDeviceTransportTypeBuiltIn else { return false }
            var inputs = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput), streams: UInt32 = 0
            return AudioObjectGetPropertyDataSize(device, &inputs, 0, nil, &streams) == noErr && streams > 0
        }
    }
}

/// Turns whatever a microphone gives into 16 kHz mono.
final class SoundConverter {
    static let rate = 16_000.0
    private let converter: AVAudioConverter
    private let target: AVAudioFormat

    init?(from format: AVAudioFormat) {
        guard let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.rate, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: format, to: target) else { return nil }
        self.target = target
        self.converter = converter
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> [Float] {
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * Self.rate / buffer.format.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return [] }
        var used = false
        converter.convert(to: out, error: nil) { _, status in
            if used { status.pointee = .noDataNow; return nil }
            used = true
            status.pointee = .haveData
            return buffer
        }
        guard out.frameLength > 0, let data = out.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: data, count: Int(out.frameLength)))
    }
}
