import AppKit

/// A short 8-bit chirp, synthesised as an 8-bit square-wave WAV so no sound file is needed.
enum Chirp {
    private static let sound: NSSound? = NSSound(data: makeWAV())

    static func play() {
        sound?.stop()
        sound?.play()
    }

    private static func makeWAV() -> Data {
        let rate = 22_050
        // Two rising blips: (start Hz, end Hz, seconds), with a short gap between.
        let notes: [(Double, Double, Double)] = [(1100, 1900, 0.07), (0, 0, 0.035), (1500, 2600, 0.06)]
        var samples: [UInt8] = []
        var phase = 0.0
        for (f0, f1, duration) in notes {
            let count = Int(Double(rate) * duration)
            for i in 0..<count {
                let t = Double(i) / Double(count)
                guard f0 > 0 else { samples.append(128); continue }
                phase += (f0 + (f1 - f0) * t) / Double(rate)
                let square: Double = phase.truncatingRemainder(dividingBy: 1) < 0.5 ? 1 : -1
                let envelope = min(1, (1 - t) * 4) // quick fade at the end of each blip
                samples.append(UInt8(128 + square * 38 * envelope))
            }
        }

        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + samples.count))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))                 // PCM, mono
        append(UInt32(rate)); append(UInt32(rate))           // sample rate, byte rate
        append(UInt16(1)); append(UInt16(8))                 // block align, 8 bits
        data.append(contentsOf: Array("data".utf8)); append(UInt32(samples.count))
        data.append(contentsOf: samples)
        return data
    }
}
