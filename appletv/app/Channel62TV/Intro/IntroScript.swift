import Foundation

/// The show, read from cues.json. Demos and events are counted in beats of the song. Chat lines have no
/// time of their own: each belongs to something that happens in a demo, so text and picture can't drift apart.
struct IntroScript: Sendable {
    /// `lead`: seconds a feature needs before its result shows. It starts that much early, to land on the beat.
    /// `hold`: seconds the song stands still after this event, because the picture does too.
    struct Event: Sendable { let name: String; let at: Double; let lead: Double; let hold: Double }
    struct Chat: Decodable, Sendable { let who: Voice; let on: String; let until: String?; let text: String }
    struct Code: Decodable, Sendable { let on: String; let snippet: String; let line: String }
    enum Voice: String, Decodable, Sendable { case sixtyTwo = "62", half }
    struct Demo: Sendable, Identifiable {
        let id: String, at: Double, length: Double, title: String
        let events: [Event], chat: [Chat], code: [Code]
    }
    /// A moment when the song waits: where in the song, when in the show, and how long.
    struct Hold: Sendable { let song: Double, at: Double, length: Double }

    let demos: [Demo]
    let holds: [Hold]
    let length: Double
    let song: Song

    private struct Raw: Decodable {
        struct Event: Decodable { let name: String; let beat: Double; let lead, hold: Double? }
        struct Demo: Decodable { let id: String; let beats: Double; let title: String; let events: [Event]; let chat: [Chat]; let code: [Code] }
        let demos: [Demo]
    }

    static func load() -> IntroScript? {
        guard let url = Bundle.main.url(forResource: "cues", withExtension: "json"), let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode(Raw.self, from: data), let song = Song.shared else { return nil }
        return IntroScript(raw, song: song)
    }

    private init(_ raw: Raw, song: Song) {
        var beat = 0.0, waited = 0.0, holds: [Hold] = [], demos: [Demo] = []
        for d in raw.demos {
            let start = song.time(ofBeat: beat) + waited
            let events = d.events.map { e in
                let sung = song.time(ofBeat: beat + e.beat), event = Event(name: e.name, at: sung + waited, lead: e.lead ?? 0, hold: e.hold ?? 0)
                if event.hold > 0 { holds.append(Hold(song: sung, at: event.at, length: event.hold)); waited += event.hold }
                return event
            }
            beat += d.beats
            demos.append(Demo(id: d.id, at: start, length: song.time(ofBeat: beat) + waited - start, title: d.title, events: events, chat: d.chat, code: d.code))
        }
        self.demos = demos
        self.holds = holds
        self.song = song
        length = song.time(ofBeat: beat) + waited
    }

    /// A remix can leave a demo out.
    func has(_ demo: String) -> Bool { demos.contains { $0.id == demo } }

    /// When something happens, in seconds from the start. The music uses this too.
    func time(_ demo: String, _ event: String) -> Double {
        demos.first { $0.id == demo }?.events.first { $0.name == event }?.at ?? 0
    }

    /// Where the song is at a moment of the show. While the song waits, this stands still.
    func songTime(at show: Double) -> Double {
        show - holds.reduce(0) { $0 + min(max(0, show - $1.at), $1.length) }
    }

    /// Anything wrong with the script: lines tied to events that don't exist, or things out of order.
    var problems: [String] {
        var found: [String] = []
        for d in demos {
            let names = Set(d.events.map(\.name))
            for c in d.chat where !names.contains(c.on) || !(c.until.map(names.contains) ?? true) { found.append("\(d.id): “\(c.text)” has no event") }
            for c in d.code where !names.contains(c.on) { found.append("\(d.id): code \(c.snippet) has no event") }
            for c in d.code where Snippets.shared.line(c.snippet, containing: c.line) == nil { found.append("\(d.id): “\(c.line)” isn't in the code marked \(c.snippet)") }
            for e in d.events where e.at >= d.at + d.length { found.append("\(d.id): \(e.name) is after the end") }
            for (a, b) in zip(d.events, d.events.dropFirst()) where b.at < a.at { found.append("\(d.id): \(b.name) is before \(a.name)") }
        }
        for (a, b) in zip(song.lines, song.lines.dropFirst()) where (b.first?.at ?? 0) <= (a.last?.at ?? 0) { found.append("the line “\(b.map(\.text).joined(separator: " "))” starts too early") }
        return found
    }
}

/// The app's own source code, copied at build time from the parts marked "intro:begin".
struct Snippets: Sendable {
    static let shared = Snippets()
    private let code: [String: [String]]

    private init() {
        let url = Bundle.main.url(forResource: "snippets", withExtension: "json")
        code = url.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([String: [String]].self, from: $0) } ?? [:]
    }
    func lines(_ name: String) -> [String] { code[name] ?? [] }
    var everything: [String] { code.keys.sorted().flatMap { code[$0] ?? [] } }
    func line(_ name: String, containing part: String) -> String? {
        lines(name).first { $0.contains(part) }.map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
