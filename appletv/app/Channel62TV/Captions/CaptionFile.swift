import Foundation
import MediaAccessibility

struct CaptionLine: Hashable, Sendable {
    let start, end: Double
    let text: String
}

/// Reads the channel's caption files (.srt) and writes them the way Apple's player wants them (.vtt).
enum CaptionFile {
    static func read(_ srt: String) -> [CaptionLine] {
        var found: [CaptionLine] = [], times: (Double, Double)?, words: [String] = []
        func finish() {
            if let times, !words.isEmpty { found.append(CaptionLine(start: times.0, end: times.1, text: words.joined(separator: "\n"))) }
            (times, words) = (nil, [])
        }
        for line in srt.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if let new = span(line) { finish(); times = new } else if line.isEmpty { finish() } else if times != nil { words.append(line) }
        }
        finish()
        return found
    }

    /// "00:01:02,500 --> 00:01:04,000"
    private static func span(_ line: String) -> (Double, Double)? {
        guard line.contains("-->") else { return nil }
        let ends = line.components(separatedBy: "-->").map { side -> Double? in
            let parts = side.trimmingCharacters(in: .whitespaces).replacing(",", with: ".").split(separator: ":").map { Double($0) }
            return parts.count == 3 && !parts.contains(nil) ? parts.reduce(0) { $0 * 60 + $1! } : nil
        }
        guard ends.count == 2, let from = ends[0], let to = ends[1], to > from else { return nil }
        return (from, to)
    }

    /// White words on the dial's deep purple box (Theme.captionBox).
    private static let look = "::cue { background-color: rgba(36, 8, 69, 0.8); color: rgba(255, 255, 255, 1) }"

    /// Whoever picked another caption style in the Apple TV's Settings gets exactly that one. The player would let ours win.
    static var viewerHasStyle: Bool { MACaptionAppearanceCopyActiveProfileID() as String != "MACaptionProfile-Default" }

    /// `firstPicture`: Bunny's films don't start at zero. Without this, every caption comes that much too early.
    /// `plain`: without our look.
    static func vtt(_ lines: [CaptionLine], firstPicture: Double, plain: Bool) -> String {
        "WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:\(Int((firstPicture * 90_000).rounded())),LOCAL:00:00:00.000\n\n" + (plain ? "" : "STYLE\n\(look)\n\n") + lines.map { line in
            let text = line.text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
            return "\(stamp(line.start)) --> \(stamp(line.end))\n\(text)\n\n"
        }.joined()
    }

    private static func stamp(_ seconds: Double) -> String {
        let ms = Int((seconds * 1000).rounded())
        return String(format: "%02d:%02d:%02d.%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    }
}
