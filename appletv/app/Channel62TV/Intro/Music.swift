import AVFoundation

/// The intro's sound: the station's theme song, plus small noises that belong to the picture.
/// It reads the same script as the picture, so when a demo pauses or crashes, so does the song.
struct Music {
    private let rate = 44_100.0
    private var left: [Float]
    private var right: [Float]
    private let script: IntroScript

    static func make(for script: IntroScript) -> AVAudioPCMBuffer? {
        var music = Music(script: script)
        music.sing()
        music.sounds()
        return music.buffer()
    }

    private init(script: IntroScript) {
        self.script = script
        left = .init(repeating: 0, count: Int((script.length + 1) * rate))
        right = left
    }

    // MARK: The song

    private mutating func sing() {
        guard let url = Bundle.main.url(forResource: "theme", withExtension: "m4a"), let file = try? AVAudioFile(forReading: url),
              file.processingFormat.sampleRate == rate, file.processingFormat.channelCount == 2,
              let song = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: song)) != nil, let sound = song.floatChannelData else { return }
        let count = Int(song.frameLength)
        // The song in one piece, moved later after every wait.
        var from = 0, shift = 0
        for hold in script.holds + [.init(song: Double(count) / rate, at: 0, length: 0)] {
            let to = min(count, Int(hold.song * rate))
            for i in from..<max(from, to) where i + shift < left.count {
                // A few milliseconds of fade at each edge, so nothing clicks.
                let edge = Float(min(1, Double(from == 0 ? 400 : i - from) / 200, Double(to - i) / 200))
                left[i + shift] = sound[0][i] * edge
                right[i + shift] = sound[1][i] * edge
            }
            from = to
            shift += Int(hold.length * rate)
        }
        stutter()
        duck()
    }

    /// A crash sounds like a crash: the last moment of the song repeats, then nothing.
    private mutating func stutter() {
        let crash = Int(script.time("resume", "crash") * rate), piece = Int(0.075 * rate)
        guard crash > piece + 200, crash + piece * 7 < left.count else { return }
        for n in 0..<6 {
            for i in 0..<piece {
                let edge = Float(min(1, Double(i) / 40, Double(piece - i) / 40)) * pow(0.86, Float(n))
                left[crash + n * piece + i] = left[crash - 200 - piece + i] * edge
                right[crash + n * piece + i] = right[crash - 200 - piece + i] * edge
            }
        }
    }

    /// The music steps back while someone talks to the remote, as it does on an Apple TV.
    private mutating func duck() {
        let from = script.time("ask", "speak"), to = script.time("ask", "open")
        guard from > 0.1, to > from else { return }      // a remix can leave this demo out
        for i in min(left.count, Int((from - 0.1) * rate))..<min(left.count, Int((to + 0.2) * rate)) {
            let t = Double(i) / rate, down = min(1, max(0, (t - from + 0.1) / 0.1)) * min(1, max(0, (to + 0.2 - t) / 0.2))
            let gain = Float(1 - 0.68 * down)
            left[i] *= gain
            right[i] *= gain
        }
    }

    // MARK: Noises

    private enum Wave { case square, sine }

    private mutating func note(_ start: Double, _ length: Double, _ midi: Double, _ wave: Wave, _ volume: Double, decay: Double, slide: Double = 0) {
        let from = Int(start * rate), count = Int(length * rate)
        guard from >= 0, from < left.count else { return }
        var phase = 0.0
        for i in 0..<min(count, left.count - from) {
            let t = Double(i) / rate
            phase += 440 * pow(2, (midi + slide * t - 69) / 12) / rate
            let v = wave == .sine ? sin(2 * .pi * phase) : phase - phase.rounded(.down) < 0.5 ? 1 : -1
            let s = Float(v * volume * min(1, Double(i) / 60) * min(1, Double(count - i) / 200) * exp(-decay * t))
            left[from + i] += s
            right[from + i] += s
        }
    }

    private mutating func noise(_ start: Double, _ length: Double, _ volume: Double, decay: Double, soft: Double = 0) {
        let from = Int(start * rate)
        guard from >= 0, from < left.count else { return }
        var seed: UInt32 = 0x62_12_62 &+ UInt32(from & 0xffff), smooth = 0.0
        for i in 0..<min(Int(length * rate), left.count - from) {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            smooth = smooth * soft + (Double(seed >> 8) / 8_388_608 - 1) * (1 - soft)
            let s = Float(smooth * volume * exp(-decay * Double(i) / rate))
            left[from + i] += s
            right[from + i] += s
        }
    }

    /// Kept quiet, and in the song's key (D), so the song stays in front.
    private mutating func sounds() {
        for i in 0..<10 { note(script.time("handshake", "syn") + Double(i) * 0.09, 0.08, [74, 78, 81, 86][i * 3 % 4], .square, 0.035, decay: 4) }
        if script.has("captions") { for e in ["en", "hi", "ru", "th", "zu", "own"] { note(script.time("captions", e), 0.3, 86, .sine, 0.08, decay: 9) } }
        if script.has("channels") { for e in ["flip1", "flip2", "flip3"] { noise(script.time("channels", e), 0.22, 0.2, decay: 14) } }
        if script.has("search") { for i in 0..<13 { noise(script.time("search", "type") + Double(i) * 0.085, 0.02, 0.16, decay: 120) } }
        if script.has("speed") { for e in ["chapters", "rewind", "next", "pip"] { noise(script.time("speed", e), 0.16, 0.18, decay: 22, soft: 0.2) } }
        if script.has("read") { for (i, e) in ["big", "bigger", "toobig"].enumerated() { note(script.time("read", e), 0.7, [38, 33, 26][i], .square, 0.12, decay: 5) } }
        if script.has("clock") { note(script.time("clock", "exact"), 0.6, 93, .sine, 0.12, decay: 6) }
        if script.has("onair") { for i in 0..<3 { note(script.time("onair", "live") + Double(i) * 0.07, 0.5, [74, 78, 81][i], .square, 0.05, decay: 5) } }
        if script.has("finale") { noise(script.time("finale", "slam"), 1.4, 0.4, decay: 4, soft: 0.6) }
        if script.has("finale") { note(script.time("finale", "slam"), 0.9, 38, .sine, 0.3, decay: 4, slide: -10) }
    }

    private func buffer() -> AVAudioPCMBuffer? {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2),
              let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(left.count)) else { return nil }
        out.frameLength = out.frameCapacity
        for i in left.indices {
            out.floatChannelData![0][i] = max(-1, min(1, left[i]))
            out.floatChannelData![1][i] = max(-1, min(1, right[i]))
        }
        return out
    }
}
