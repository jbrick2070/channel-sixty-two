import SwiftUI

/// The song's words, sung along on screen. A marigold hops from word to word on the beat.
/// The words take part in whatever is being shown: they change language, freeze, crash, shrink and grow.
struct LyricsView: View {
    let director: IntroDirector

    static let base = 50.0
    private static let font: UIFont = {
        let black = UIFont.systemFont(ofSize: base, weight: .black)
        return UIFont(descriptor: black.fontDescriptor.withDesign(.rounded) ?? black.fontDescriptor, size: base)
    }()
    @MainActor private static var widths: [String: Double] = [:]
    @MainActor private static func width(_ word: String) -> Double {
        if let known = widths[word] { return known }
        let measured = Double((word as NSString).size(withAttributes: [.font: font]).width)
        widths[word] = measured
        return measured
    }

    /// Everything about this frame that depends on the demo.
    private struct Look {
        var size = LyricsView.base, middle = CGPoint(x: 960, y: 872), opacity = 1.0
        var flip = 1.0, shift = 0.0, crash = 0.0, noise = false
        var hop = 46.0      // how high the marigold may jump
    }

    private func look(at show: Double) -> Look {
        let script = director.script, happened = director.happened, calm = director.calm
        var look = Look()
        func since(_ event: String) -> Double { happened.contains(event) ? show - script.time(director.demo.id, event) : -1 }
        func ease(_ t: Double, _ length: Double) -> Double { let p = calm ? (t >= 0 ? 1 : 0) : min(1, max(0, t / length)); return p * p * (3 - 2 * p) }
        switch director.demo.id {
        case "handshake": look.noise = !calm
        case "search": if happened.contains("open") { look.hop = 8 }      // stays below the film's own captions
        case "channels":
            for e in ["flip1", "flip2", "flip3"] { let t = since(e); if t >= 0, t < 0.22, !calm { look.shift = -90 * pow(1 - t / 0.22, 2) } }
        case "list":
            let t = since("switch")
            if t >= 0, t < 0.6, !calm { look.flip = cos(ease(t, 0.6) * 2 * .pi) }
        case "speed": look.size *= 1 - 0.56 * ease(since("pip"), 0.35)
        case "captions": look.size *= 1.25; look.hop = 8
        case "read": look.size *= 1 + 0.3 * ease(since("bigger"), 0.2) + 0.4 * ease(since("toobig"), 0.2)
        case "ask": look.opacity = 1 - 0.65 * (ease(since("speak"), 0.15) - ease(since("open"), 0.2))
        case "resume": if happened.contains("crash"), !happened.contains("resume") { look.crash = max(0, since("crash") - 0.12) }
        case "finale":
            look.size = happened.contains("which") ? 74 : 112
            look.middle.y = 800
            if happened.contains("slam") { look.opacity = 0 }
        default: break
        }
        return look
    }

    var body: some View {
        TimelineView(.animation) { _ in
            let now = director.songTime, look = look(at: director.time), song = director.script.song
            let language = director.demo.id == "captions" ? director.captions.language : "en"
            let line = song.line(at: now).map { song.chanted($0, in: language) }
            let widths = (line ?? []).map { Self.width($0.text) }
            let beat = song.beat(at: now), humming = director.demo.id == "clock", calm = director.calm, show = director.time
            Canvas { context, _ in
                context.opacity = look.opacity
                if let line {
                    draw(line, widths, at: now, show: show, look, calm: calm, in: context)
                } else if humming {
                    hum(beat, look, calm: calm, in: context)
                }
            }
        }
        .frame(width: 1920, height: 1080)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ line: [Song.Word], _ widths: [Double], at now: Double, show: Double, _ look: Look, calm: Bool, in context: GraphicsContext) {
        // intro:begin lyrics
        // Which word is being sung right now.
        let sung = line.lastIndex { $0.at <= now } ?? -1
        // intro:end
        let gap = 17.0, whole = widths.reduce(0, +) + gap * Double(widths.count - 1)
        let scale = min(look.size / Self.base, 1720 / whole), left = look.middle.x - whole * scale / 2
        var centers: [Double] = [], x = left
        for w in widths { centers.append(x + w * scale / 2); x += (w + gap) * scale }

        for (i, word) in line.enumerated() {
            var c = context
            let age = now - word.at, lit = i <= sung
            c.translateBy(x: centers[i], y: look.middle.y + look.shift)
            if look.crash > 0 {
                let n = CodeRain.random(i * 11 + 3), late = max(0, look.crash - n * 0.15)
                if calm { c.opacity *= 0.3 } else {
                    c.translateBy(x: (n - 0.5) * late * 160, y: late * late * 620)
                    c.rotate(by: .radians((n - 0.5) * late * 5))
                }
            }
            let kick = lit && !calm ? exp(-age * 9) : 0, pop = 1 + 0.07 * kick
            c.translateBy(x: 0, y: -9 * kick)
            c.scaleBy(x: scale * pop, y: scale * pop * look.flip)
            let scrambled = look.noise && !lit
            let text = scrambled ? Self.static(word.text.count, seed: i * 97 + Int(show * 16)) : word.text
            let glyphs = Text(text).font(Font(Self.font))
            let shade = c.resolve(glyphs.foregroundStyle(.black.opacity(0.85)))
            for d in [CGPoint(x: 3, y: 4), CGPoint(x: -3, y: 2), CGPoint(x: 2, y: -3)] { c.draw(shade, at: d) }
            c.draw(c.resolve(glyphs.foregroundStyle(lit ? Theme.yellow : scrambled ? Theme.green.opacity(0.8) : .white.opacity(0.78))), at: .zero)
        }

        guard look.crash == 0 else { return }
        // The marigold: from word to word, touching each one exactly when it's sung.
        let low = look.hop < 20, top = look.middle.y + look.shift - (low ? 38 * scale + 6 : 46 * scale + 14)
        var spot = CGPoint(x: centers[max(0, sung)], y: top)
        if sung < 0 {
            spot.y -= calm ? 0 : look.hop * min(1, (line[0].at - now) / 0.3)
        } else if sung + 1 < line.count {
            let length = line[sung + 1].at - line[sung].at, p = min(1, (now - line[sung].at) / length)
            spot.x += (centers[sung + 1] - centers[sung]) * (calm ? 0 : p)
            spot.y -= calm ? 0 : sin(p * .pi) * min(look.hop, 24 + 70 * length)
        } else {
            let age = now - line[sung].at
            spot.y -= calm ? 0 : abs(sin(age * .pi / 0.4)) * min(look.hop, 30) * exp(-age * 2)
        }
        Self.marigold(at: spot, radius: (low ? 12 : 17) * max(0.7, min(1.6, scale)), turn: calm ? 0 : now * 2.2, in: context)
    }

    /// No words here, so the marigold keeps the beat on a row of notes.
    private func hum(_ beat: Double, _ look: Look, calm: Bool, in context: GraphicsContext) {
        let count = 8, now = Int(beat) % count, part = beat - beat.rounded(.down)
        for i in 0..<count {
            let c = context, x = 960 + (Double(i) - 3.5) * 92
            let note = Text(i % 2 == 0 ? "♪" : "♫").font(.system(size: 52, weight: .black, design: .rounded))
            c.draw(note.foregroundStyle(.black.opacity(0.85)), at: CGPoint(x: x + 3, y: look.middle.y + 4))
            c.draw(note.foregroundStyle(i == now ? Theme.yellow : .white.opacity(0.6)), at: CGPoint(x: x, y: look.middle.y))
        }
        let next = (now + 1) % count, from = 960 + (Double(now) - 3.5) * 92, to = 960 + (Double(next) - 3.5) * 92
        let spot = calm ? CGPoint(x: from, y: look.middle.y - 46) : CGPoint(x: from + (to - from) * part, y: look.middle.y - 46 - sin(part * .pi) * 40)
        Self.marigold(at: spot, radius: 17, turn: calm ? 0 : beat * 0.9, in: context)
    }

    private static func marigold(at spot: CGPoint, radius: Double, turn: Double, in context: GraphicsContext) {
        for (ring, color) in [(1.0, Color(red: 0.86, green: 0.33, blue: 0.05)), (0.66, Color(red: 0.92, green: 0.47, blue: 0.1)), (0.34, Color(red: 0.92, green: 0.66, blue: 0.16))] {
            for petal in 0..<9 {
                let a = turn + Double(petal) * 2 * .pi / 9 + ring, r = radius * ring * 0.72, side = radius * 0.62
                context.fill(Path(ellipseIn: CGRect(x: spot.x + cos(a) * r - side / 2, y: spot.y + sin(a) * r - side / 2, width: side, height: side)), with: .color(color))
            }
        }
    }

    /// "Turn the static into sunshine": words that haven't been sung yet are still static.
    private static func `static`(_ count: Int, seed: Int) -> String {
        let signs = Array("01{}<>/=;:#%&@$?+*")
        return String((0..<count).map { signs[Int(CodeRain.random(seed * 13 + $0 * 7) * Double(signs.count)) % signs.count] })
    }
}
