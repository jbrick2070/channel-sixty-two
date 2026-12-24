import SwiftUI

/// One feature being shown for real.
@MainActor
protocol IntroDemo: AnyObject {
    /// Loads films ahead of time, so the demo starts on the beat.
    func prepare(_ director: IntroDirector) async
    /// Makes something happen. `landed` is called once it's really on screen, with a measurement if there is one.
    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void)
    func tick(_ time: Double)
    func end()
}

extension IntroDemo {
    func tick(_ time: Double) {}
    func end() {}
}

/// Runs the show. Every frame it asks the clock for the time, and starts whatever is due.
@MainActor @Observable
final class IntroDirector {
    struct Said: Equatable { let id: Int; let text: String }
    /// `seen` is false when the picture didn't report back in time, and the line was said without it.
    struct Log: Codable { let demo, event: String; let planned, begun, landed: Double; let seen: Bool }
    private struct Report: Codable { let events: [Log]; let slowestFrame: [String: Double]; let calls: [String]; let problems: [String]; let music: Bool }

    let script: IntroScript
    let feed: Feed
    /// The dial as it is on the web right now. Everything else in the show comes from the catalog in the app.
    @ObservationIgnored private(set) var dialFeed: Feed
    @ObservationIgnored private(set) var stations: [Dial.Station]
    let index: CaptionIndex?
    let calls = HomeCalls()
    let calm = UIAccessibility.isReduceMotionEnabled

    private(set) var demo: IntroScript.Demo
    private(set) var happened: Set<String> = []
    private(set) var sixtyTwo: Said?
    private(set) var half: Said?
    private(set) var codeLine = ""
    private(set) var snippet = ""
    private(set) var reading = ""
    private(set) var ended = false
    private(set) var worstDelay = 0.0

    // Read once per frame by the views that move; not watched for changes.
    @ObservationIgnored private(set) var time = 0.0
    @ObservationIgnored private(set) var songTime = 0.0
    @ObservationIgnored private(set) var rainTime = 0.0
    @ObservationIgnored private(set) var framesPerSecond = 0
    @ObservationIgnored private(set) var log: [Log] = []

    @ObservationIgnored let captions = CaptionsDemo()
    @ObservationIgnored let clockDemo = ClockDemo()
    @ObservationIgnored let channelsDemo = ChannelsDemo()
    @ObservationIgnored let search = SearchDemo()
    @ObservationIgnored let resume = ResumeDemo()
    @ObservationIgnored let speed = SpeedDemo()
    @ObservationIgnored let together = TogetherDemo()
    @ObservationIgnored let onAir = OnAirDemo()
    @ObservationIgnored let ask = AskDemo()
    @ObservationIgnored let list = ListDemo()
    @ObservationIgnored let read = ReadDemo()
    @ObservationIgnored let finale = FinaleDemo()

    @ObservationIgnored private let clock = IntroClock()
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var begun: Set<String> = []
    @ObservationIgnored private var lines = 0
    @ObservationIgnored private var frames: [Double] = []
    @ObservationIgnored private var slowest: [String: Double] = [:]
    @ObservationIgnored private var music: AVAudioPCMBufferBox?
    @ObservationIgnored private var preparing: [Task<Void, Never>] = []

    /// The rain covers the whole screen at the start and at the end.
    var wide: Bool { demo.id == "handshake" || demo.id == "finale" }
    var demoTime: Double { time - demo.at }

    init?(feed: Feed) {
        guard let script = IntroScript.load(), let first = script.demos.first else { return nil }
        self.script = script
        self.feed = feed
        dialFeed = feed
        stations = Dial.stations(in: feed)
        index = script.has("search") ? CaptionIndex() : nil      // reading 28,000 lines takes a moment
        demo = first
        script.problems.forEach { print("INTRO SCRIPT:", $0) }
    }

    private func performer(_ id: String) -> (any IntroDemo)? {
        switch id {
        case "captions": captions
        case "clock": clockDemo
        case "channels": channelsDemo
        case "search": search
        case "resume": resume
        case "speed": speed
        case "together": together
        case "onair": onAir
        case "ask": ask
        case "list": list
        case "read": read
        case "finale": finale
        default: nil
        }
    }

    /// The show that's on. Its last notes play on over Home, until something else wants to be heard.
    static weak var onAir: IntroDirector?

    func start() async {
        Self.onAir = self
        let options = UserDefaults.standard, from = options.double(forKey: "introStart")
        calls.start(films: feed.rows.flatMap(\.films))
        let script = script
        async let sound = Task.detached(priority: .userInitiated) { AVAudioPCMBufferBox(Music.make(for: script)) }.value
        await captions.prepare(self)
        music = await sound
        guard !ended else { return }      // the viewer has left already
        dialFeed = FeedStore.shared.latest ?? feed
        stations = Dial.stations(in: dialFeed)
        // Everything after the captions gets ready while the show is already running.
        let later = script.demos.filter { $0.id != "captions" }.compactMap { performer($0.id) }
        time = from
        songTime = script.songTime(at: from)
        preparing = later.map { demo in Task { await demo.prepare(self) } }
        if from > 0 { try? await Task.sleep(for: .seconds(4)) }
        guard !ended else { return }
        demo = script.demos.last { $0.at <= from } ?? demo
        clock.start(music: music?.buffer, at: from, muted: options.bool(forKey: "introMute"))
        let link = CADisplayLink(target: Beat { [weak self] in self?.frame() }, selector: #selector(Beat.fire))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        guard !ended else { return }
        ended = true
        link?.invalidate()
        link = nil
        clock.stop()
        preparing.forEach { $0.cancel() }
        calls.stop()
        script.demos.forEach { performer($0.id)?.end() }
        CodePage.forget()
        if UserDefaults.standard.bool(forKey: "introLog"), let data = try? JSONEncoder().encode(Report(events: log, slowestFrame: slowest, calls: calls.calls.map { "\($0.id): \($0.answer ?? "-")" } + [calls.clipsLine], problems: script.problems, music: clock.usesMusic)) {
            try? data.write(to: URL.cachesDirectory.appending(path: "intro-log.json"))
        }
    }

    /// The moment a demo's event will happen, as a real date.
    func date(of event: String, in demo: String) -> Date { Date().addingTimeInterval(script.time(demo, event) - time) }

    // intro:begin director
    private func frame() {
        let before = time
        time = clock.now
        // The rain falls to the music: when the song waits, every character stops where it is.
        let song = script.songTime(at: time)
        rainTime += song - songTime
        songTime = song
        frames = frames.filter { time - $0 < 1 } + [time]
        framesPerSecond = frames.count
        slowest[demo.id] = max(slowest[demo.id] ?? 0, time - before)
        if time >= script.length { return stop() }
        if let next = script.demos.last(where: { $0.at <= time }), next.id != demo.id { change(to: next) }
        for event in demo.events where !begun.contains(event.name) && time + event.lead >= event.at { begin(event) }
        performer(demo.id)?.tick(demoTime)
    }

    /// The demo acts first. Its chat line appears in the same moment the picture shows it.
    private func begin(_ event: IntroScript.Event) {
        begun.insert(event.name)
        let scene = demo, planned = event.at, start = time
        var done = false
        // Weak, because the demos keep this for a while: the show must be gone from memory once it's over.
        let land: @MainActor (String?, Bool) -> Void = { [weak self] measured, seen in
            guard let self, !done else { return }
            done = true
            guard demo.id == scene.id else { return }
            say(event.name, in: scene)
            if let measured { reading = measured }
            worstDelay = max(worstDelay, clock.now - planned)
            log.append(Log(demo: scene.id, event: event.name, planned: planned, begun: start, landed: clock.now, seen: seen))
        }
        happened.insert(event.name)
        if let performer = performer(scene.id) {
            performer.begin(event.name) { land($0, true) }
            Task { try? await Task.sleep(for: .milliseconds(350)); land(nil, false) }
        } else {
            land(nil, true)
        }
    }
    // intro:end

    private func change(to next: IntroScript.Demo) {
        performer(demo.id)?.end()
        demo = next
        begun = []
        happened = []
        sixtyTwo = nil
        half = nil
        reading = ""
    }

    private func say(_ event: String, in scene: IntroScript.Demo) {
        if let gone = scene.chat.first(where: { $0.until == event }) { if gone.who == .half { half = nil } else { sixtyTwo = nil } }
        for line in scene.chat where line.on == event {
            lines += 1
            let said = Said(id: lines, text: fill(line.text))
            if line.who == .half { half = said } else { sixtyTwo = said }
        }
        if let code = scene.code.first(where: { $0.on == event }) {
            snippet = code.snippet
            codeLine = Snippets.shared.line(code.snippet, containing: code.line) ?? ""
        }
        if scene.id == "handshake", event == "clips" { reading = calls.checkTime.isEmpty ? "" : "\(calls.checksum)   \(calls.checkTime)" }
        if scene.id == "finale", event == "slam" { reading = String(format: "every line within %.0f ms of its cue", worstDelay * 1000) }
    }

    private func fill(_ text: String) -> String {
        guard text.contains("{") else { return text }
        let clock = AtomicClock.shared, off = Int(abs(clock.offset) * 1000), known = clock.state == .answered
        return text
            .replacingOccurrences(of: "{clips}", with: calls.clipsLine)
            .replacingOccurrences(of: "{languages}", with: "\(feed.captionLanguageCount)")
            .replacingOccurrences(of: "{channels}", with: "\(stations.count)")
            .replacingOccurrences(of: "{offset}", with: known ? "your apple tv is \(off.formatted()) ms off." : "line's busy. using our own watch.")
            .replacingOccurrences(of: "{early}", with: !known ? "I'LL TRY THE SPEAKING CLOCK." : off < 50 ? "NAILED IT." : clock.offset > 0 ? "I KNEW IT. I'M LATE." : "I KNEW IT. I'M EARLY.")
    }

    private final class Beat: NSObject {
        let action: @MainActor () -> Void
        init(_ action: @escaping @MainActor () -> Void) { self.action = action }
        @MainActor @objc func fire() { action() }
    }
}

import AVFoundation
/// Carries the finished music from the background task to the main one.
struct AVAudioPCMBufferBox: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer?
    init(_ buffer: AVAudioPCMBuffer?) { self.buffer = buffer }
}
