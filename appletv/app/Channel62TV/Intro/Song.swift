import Foundation

/// The station's own song, "We Like You!": where its beats fall, and when each word is sung.
/// Times are seconds into theme.m4a. Made by appletv/scripts/make-theme.mjs.
struct Song: Decodable, Sendable {
    struct Word: Decodable, Sendable { let at: Double; let text: String }

    let beats: [Double]
    let lines: [[Word]]
    let chant: [String: [String: String]]

    static let shared: Song? = {
        guard let url = Bundle.main.url(forResource: "theme", withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Song.self, from: data)
    }()

    // intro:begin song
    /// The second a beat falls on. The band speeds up and slows down a little, so every beat was measured.
    func time(ofBeat beat: Double) -> Double {
        let i = min(max(0, Int(beat)), beats.count - 2)
        return beats[i] + (beat - Double(i)) * (beats[i + 1] - beats[i])
    }

    /// The line being sung. The next one appears just before its first word.
    func line(at time: Double) -> [Word]? {
        guard let i = lines.lastIndex(where: { $0[0].at - 0.3 <= time }) else { return nil }
        return time < (lines[i].last?.at ?? 0) + 1.1 ? lines[i] : nil
    }
    // intro:end

    /// Beats since the start, for things that move with the music.
    func beat(at time: Double) -> Double {
        let i = max(0, (beats.lastIndex { $0 <= time } ?? 0)), next = min(i + 1, beats.count - 1)
        guard next > i else { return Double(i) }
        return Double(i) + (time - beats[i]) / (beats[next] - beats[i])
    }

    /// A chanted line in another language.
    func chanted(_ line: [Word], in language: String) -> [Word] {
        guard language != "en", let first = line.first, let last = line.last, let text = chant[line.map(\.text).joined(separator: " ")]?[language] else { return line }
        let words = text.split(separator: " ")
        return words.enumerated().map { i, w in Word(at: first.at + (last.at - first.at) * Double(i) / Double(max(1, words.count - 1)), text: String(w)) }
    }
}
