import Foundation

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
