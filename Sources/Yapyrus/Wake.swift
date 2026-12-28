import AVFoundation
import AppKit
import CoreAudio

/// The ways to wake Yapyrus without touching the keyboard. Both need the microphone on, so both start switched off.
enum Wake {
    static let clapsSetting = "wakeOnClaps"
    static let wordsSetting = "wakeOnWords"
    static let phraseSetting = "wakePhrase"
    static let usualPhrase = "Wake up"

    static var onClaps: Bool { UserDefaults.standard.bool(forKey: clapsSetting) }
    static var onWords: Bool { UserDefaults.standard.bool(forKey: wordsSetting) }
    static var phrase: String {
        let own = UserDefaults.standard.string(forKey: phraseSetting) ?? ""
        return own.contains(where: \.isLetter) ? own : usualPhrase
    }

    /// What was said after the wake phrase, which may be nothing. Nil if it wasn't said first.
    static func rest(of heard: String, after phrase: String) -> String? {
        let wanted = Phrase.parts(phrase)
        guard !wanted.isEmpty, let word = try? NSRegularExpression(pattern: #"[\p{L}\p{N}'’]+"#) else { return nil }
        var said = word.matches(in: heard, range: NSRange(heard.startIndex..., in: heard)).compactMap { Range($0.range, in: heard) }
        if let first = said.first, ["hey", "ok", "okay"].contains(heard[first].lowercased()), first != said.last { said.removeFirst() }
        guard said.count >= wanted.count, zip(said, wanted).allSatisfy({ Phrase.alike(Phrase.parts(String(heard[$0])).joined(), $1) }) else { return nil }
        return heard[said[wanted.count - 1].upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?-"))
    }
}

/// Cuts a stream of sound into the short things people say, and drops the long ones.
struct SpeechCutter {
    private static let frame = 512 // 32 milliseconds
    private static let longest = 8 * 16_000
    private static let pause = 22 // frames, about 0.7 seconds

    private var spare: [Float] = []
    private var kept: [Float] = []
    private var quiet = 0
    private var loud = 0
    private var background: Float = 0.003
    private var tooLong = false

    /// Returns something just said, once there's a pause after it.
    mutating func hear(_ samples: [Float]) -> [Float]? {
        spare += samples
        var said: [Float]?
        while spare.count >= Self.frame {
            let frame = Array(spare.prefix(Self.frame))
            spare.removeFirst(Self.frame)
            if let done = step(frame) { said = done }
        }
        return said
    }

    private mutating func step(_ frame: [Float]) -> [Float]? {
        let loudness = (frame.reduce(0) { $0 + $1 * $1 } / Float(frame.count)).squareRoot()
        let speaking = loudness > max(0.006, background * 3)
        if !speaking { background += (loudness - background) * 0.03 }
        kept += frame

        if speaking { loud += 1; quiet = 0 } else { quiet += 1 }
        if loud == 0 {
            // A third of a second is kept, so the start of a word isn't lost.
            if kept.count > 5_600 { kept.removeFirst(kept.count - 5_600) }
            return nil
        }
        if kept.count > Self.longest { kept = []; tooLong = true }
        guard quiet >= Self.pause else { return nil }
        defer { kept = []; loud = 0; quiet = 0; tooLong = false }
        return tooLong || loud < 6 ? nil : kept
    }
}

/// Listens for claps or the wake phrase. Sound is checked on this Mac and thrown away.
final class WakeListener: @unchecked Sendable {
    var onClaps: @MainActor () -> Void = {}
    var onSpeech: @MainActor ([Float]) -> Void = { _ in }
    private let queue = DispatchQueue(label: "yapyrus.wake")
    private var engine: AVAudioEngine?
    private var observer: NSObjectProtocol?
    private var listening = (claps: false, words: false)

    func listen(claps: Bool, words: Bool) {
        queue.async {
            guard self.listening != (claps, words) || (claps || words) != (self.engine != nil) else { return }
            self.close()
            self.listening = (claps, words)
            if claps || words { self.open() }
        }
    }

    private func close() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    private func open() {
        let engine = AVAudioEngine()
        // The Mac's own microphone, because keeping a headset's on would spoil the sound of music.
        // A Mac without one, such as a Mac mini, uses whichever is chosen in System Settings.
        if var device = Self.builtInMicrophone() {
            guard let unit = engine.inputNode.audioUnit,
                  AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device,
                                       UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr else { return }
        }
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0, let converter = SoundConverter(from: format) else { return }
        var claps = ClapDetector(), speech = SpeechCutter()
        let listening = listening
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            let sound = converter.convert(buffer)
            if listening.claps, claps.hear(sound) { Task { @MainActor in self.onClaps() } }
            if listening.words, let said = speech.hear(sound) { Task { @MainActor in self.onSpeech(said) } }
        }
        do { try engine.start() } catch { return }
        self.engine = engine
        // Plugging in headphones can stop it, so start again.
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.queue.async {
                guard let engine = self.engine, !engine.isRunning else { return }
                self.close()
                self.open()
            }
        }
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
