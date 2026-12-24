import AVFoundation
import SwiftUI

// Each class shows one feature by really doing it. The parts between "intro:begin" and "intro:end"
// are also what falls down the screen while the demo runs.

// MARK: Captions

@MainActor @Observable
final class CaptionsDemo: IntroDemo {
    static let languages = [("en", "English"), ("hi", "हिन्दी"), ("ru", "Русский"), ("th", "ไทย"), ("zu", "isiZulu")]
    private(set) var language = "en"
    @ObservationIgnored let reel = Reel(clip: "clip-manhattan")

    func prepare(_ director: IntroDirector) async {
        await reel?.loadCaptions()
        reel?.showCaptions("en") { _, _ in }
        await reel?.cue(at: 1.2)      // 1:00.2 in the film: "Can everybody see Manhattan?"
    }

    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        guard let reel else { return landed(nil) }
        if event == "en" {
            reel.listen { _ in landed(nil) }
            return reel.roll()
        }
        let viewer = Locale.current.language.languageCode?.identifier ?? "en"
        let wanted = event == "own" ? (reel.captionLanguages.contains(viewer) ? viewer : "en") : event
        reel.showCaptions(wanted) { [weak self] _, ms in
            self?.language = wanted
            landed(String(format: "new captions after %.0f ms", ms))
        }
    }

    func end() { reel?.pause() }
}

// MARK: Exact time

@MainActor @Observable
final class ClockDemo: IntroDemo {
    private(set) var exact = false

    func prepare(_ director: IntroDirector) async {}
    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        let clock = AtomicClock.shared
        if event == "exact", clock.state == .answered {
            exact = true
            return landed(String(format: "time.nist.gov answered in %.0f ms", clock.roundTrip * 1000))
        }
        landed(nil)
    }
}

// MARK: The dial

@MainActor @Observable
final class ChannelsDemo: IntroDemo {
    struct Tuned: Identifiable { let mhz: Double; let channel: Channel; let film: Film; let position: Double; let reel: Reel; var start = 0.0; var id: String { "\(mhz) \(film.id)" } }
    private(set) var tuned: [Tuned] = []
    private(set) var current = 0
    @ObservationIgnored private var streaming = false
    @ObservationIgnored private var begun = false
    @ObservationIgnored private var landed: (@MainActor (String?) -> Void)?
    @ObservationIgnored private var flippedAt = 0.0
    @ObservationIgnored private var startedFrom = 0.0

    /// Tunes three stations of the dial to the second they'll be at when the viewer turns to them.
    func prepare(_ director: IntroDirector) async {
        let colourful = ["festival-cuts", "festival-honors", "visual-shorts"]
        let titles = director.dialFeed.rows.filter { colourful.contains($0.id) }.map(\.title)
        let first = director.stations.filter { titles.contains($0.channel.title) }
        let others = director.stations.filter { !titles.contains($0.channel.title) }
        let turns = (1...3).map { director.date(of: "flip\($0)", in: "channels").addingTimeInterval(AtomicClock.shared.offset) }
        // Nothing in the intro flashes, so a station isn't used if a film with that warning is on during the demo.
        let calm = (first + others).filter { station in turns.allSatisfy { station.channel.onNow(at: $0)?.film.flashes == false } }
        // First the three stations, then their order: the hand moves one way across the dial.
        var live: [Tuned] = []
        for (station, moment) in zip(calm.prefix(3).sorted { $0.mhz < $1.mhz }, turns) {
            let channel = station.channel
            guard let on = channel.onNow(at: moment) else { continue }
            let reel = Reel(url: Offline.pretend ? URL(string: "https://offline.invalid/playlist.m3u8")! : on.film.stream)
            reel.player.currentItem?.preferredMaximumResolution = CGSize(width: 1280, height: 720)      // they must be here within seconds
            reel.player.currentItem?.preferredForwardBufferDuration = 3
            live.append(Tuned(mhz: station.mhz, channel: channel, film: on.film, position: on.position, reel: reel))
        }
        tuned = await clips(for: live, director)
        // A seek on a slow line can take forever, so the streams have a deadline and nobody waits for them longer.
        let cues = live.map { t in Task { await t.reel.cue(at: t.position, timeout: 9) } }
        let limit = CACurrentMediaTime() + 9
        while !live.allSatisfy(\.reel.ready), CACurrentMediaTime() < limit, !begun, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
        if !live.isEmpty, live.allSatisfy(\.reel.ready), !begun, !Task.isCancelled {
            tuned.forEach { $0.reel.close() }
            tuned = live
            streaming = true
        } else {
            cues.forEach { $0.cancel() }
            live.forEach { $0.reel.close() }
        }
    }

    /// Without internet, or on a slow line, the same demo runs with films that are in the app, each on its own station.
    private func clips(for live: [Tuned], _ director: IntroDirector) async -> [Tuned] {
        let films = director.dialFeed.rows.flatMap(\.films)
        var spare: [Tuned] = []
        for (t, (clip, id, start)) in zip(live, [("clip-golden-preview", "golden-gate-glide", 78.0), ("clip-penguin", "art-deja-vu", 29.0), ("clip-snake", "art-year-of-the-snake", 96.0)]) {
            guard let film = films.first(where: { $0.id == id }), let reel = Reel(clip: clip) else { continue }
            await reel.cue(at: 0)
            let home = director.stations.first { $0.channel.films.contains { $0.id == id } }
            spare.append(Tuned(mhz: home?.mhz ?? t.mhz, channel: home?.channel ?? t.channel, film: film, position: start, reel: reel, start: start))
        }
        return spare.sorted { $0.mhz < $1.mhz }
    }

    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        begun = true
        let next = (Int(event.suffix(1)) ?? 1) - 1
        guard tuned.indices.contains(next) else { return landed(nil) }
        tuned[current].reel.pause()
        let reel = tuned[next].reel
        flippedAt = CACurrentMediaTime()
        startedFrom = reel.seconds
        self.landed = landed
        reel.roll()
        withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .snappy(duration: 0.22)) { current = next }
    }

    /// The flip has landed once the new channel's picture is moving.
    func tick(_ time: Double) {
        guard let landed, tuned.indices.contains(current), tuned[current].reel.seconds > startedFrom else { return }
        self.landed = nil
        landed(streaming ? String(format: "turn to picture: %.0f ms", (CACurrentMediaTime() - flippedAt) * 1000) : "films from the app")
    }

    func end() { tuned.forEach { $0.reel.pause() } }
}

// MARK: Find any line

@MainActor @Observable
final class SearchDemo: IntroDemo {
    static let words = "see manhattan"
    static let pace = 0.085        // seconds a letter
    private(set) var typed = ""
    private(set) var hits: [CaptionIndex.Hit] = []
    private(set) var count = 0
    private(set) var opened = false
    @ObservationIgnored let reel = Reel(clip: "clip-manhattan")
    @ObservationIgnored private var index: CaptionIndex?
    @ObservationIgnored private var landed: (@MainActor (String?) -> Void)?
    private(set) var chosen: CaptionIndex.Hit?

    func prepare(_ director: IntroDirector) async {
        index = director.index
        await reel?.loadCaptions()
        reel?.showCaptions("en") { _, _ in }
        await reel?.cue(at: 1.2)
    }

    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        switch event {
        case "open":
            chosen = hits.first { $0.filmID == "featured-big-banana-ru" }
            reel?.colorCaptions(yellow: true)      // the found line, in the same yellow as in the list
            reel?.roll()
            withAnimation(.snappy(duration: 0.3)) { opened = true }
            landed(nil)
        case "reply":
            // Lands together with the film's next line.
            reel?.colorCaptions(yellow: false)
            reel?.listen { words in if words.localizedCaseInsensitiveContains("background") { landed(nil) } }
        default:
            landed(nil)
        }
    }

    /// A letter every 0.085 seconds, and a full search after each one. The list changes at once: a fade would smear the lines.
    func tick(_ time: Double) {
        let letters = String(Self.words.prefix(Int(time / Self.pace) + 1))
        guard letters != typed, !opened, let index else { return }
        typed = letters
        let start = CACurrentMediaTime(), found = index.search(letters)
        milliseconds = (CACurrentMediaTime() - start) * 1000
        count = found.count
        hits = Array(found.hits.sorted { ($0.language == "en" ? 0 : 1, $0.id) < ($1.language == "en" ? 0 : 1, $1.id) }.prefix(5))
    }
    private(set) var milliseconds = 0.0
    var lineCount: Int { index?.lineCount ?? 0 }

    func end() { reel?.pause() }
}

// MARK: Resume in another room

@MainActor @Observable
final class ResumeDemo: IntroDemo {
    private(set) var crashed = false
    private(set) var resumed = false
    private(set) var saved = 0.0
    @ObservationIgnored let livingRoom = Reel(clip: "clip-snake")
    @ObservationIgnored let bedroom = Reel(clip: "clip-snake")
    @ObservationIgnored private let store = UserDefaults.standard
    /// The clip begins 1:36 into the film.
    static let clipStart = 96.0

    func prepare(_ director: IntroDirector) async {
        await livingRoom?.cue(at: 1)
        await bedroom?.cue(at: 0)
    }

    // intro:begin resume
    /// Remembers the exact moment, the way the app does whenever a film stops.
    private func save(_ film: String, at seconds: Double) {
        store.set(seconds, forKey: "position.\(film)")
    }

    /// Opens the film on another screen, on the very same frame.
    private func resume(_ film: String, on screen: Reel) async -> Double {
        let seconds = store.double(forKey: "position.\(film)")
        await screen.player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        return screen.seconds
    }
    // intro:end

    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        guard let livingRoom, let bedroom else { return landed(nil) }
        switch event {
        case "boast":
            livingRoom.roll()
            landed(nil)
        case "crash":
            livingRoom.pause()
            saved = livingRoom.seconds
            save("intro", at: saved)
            crashed = true
            landed(nil)
        case "resume":
            Task {
                let found = await resume("intro", on: bedroom)
                withAnimation(.easeOut(duration: 0.15)) { resumed = true }
                bedroom.roll()
                landed("frames lost: \(Int((abs(found - saved) * 30).rounded()))")
            }
        default:
            landed(nil)
        }
    }

    func end() { livingRoom?.pause(); bedroom?.pause(); store.removeObject(forKey: "position.intro") }
}

// MARK: Speed round

@MainActor @Observable
final class SpeedDemo: IntroDemo {
    enum Part { case chapters, rewind, next, corner }
    struct Chapter { let title: String; let start: Double }
    static let chapters = [Chapter(title: "The tunnel", start: 0), Chapter(title: "Green hills", start: 3), Chapter(title: "Floating rings", start: 6)]
    private(set) var part = Part.chapters
    private(set) var chapter = 0
    private(set) var strip: [UIImage] = []
    private(set) var inCorner = false
    @ObservationIgnored private weak var director: IntroDirector?
    @ObservationIgnored let film = Reel(clip: "clip-demoscene")
    @ObservationIgnored let next = Reel(clip: "clip-penguin")

    func prepare(_ director: IntroDirector) async {
        self.director = director
        await film?.cue(at: 0)
        await next?.cue(at: 0)
        if let url = Bundle.main.url(forResource: "clip-snake", withExtension: "mp4") { strip = await images(for: url) }
    }

    // intro:begin speed
    private func jump(to chapter: Chapter) {
        film?.player.seek(to: chapter.time, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// The small pictures shown while rewinding.
    private func images(for film: URL) async -> [UIImage] {
        let maker = AVAssetImageGenerator(asset: AVURLAsset(url: film))
        maker.maximumSize = CGSize(width: 480, height: 270)
        var pictures: [UIImage] = []
        for second in stride(from: 0.0, to: 7.6, by: 0.4) {
            if let shot = try? await maker.image(at: CMTime(seconds: second, preferredTimescale: 600)) { pictures.append(UIImage(cgImage: shot.image)) }
        }
        return pictures
    }

    private func startNext() { next?.player.playImmediately(atRate: 1) }
    private func shrink() { withAnimation(.snappy(duration: 0.4)) { inCorner = true } }
    // intro:end

    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        switch event {
        case "chapters": part = .chapters; film?.roll()
        case "rewind": part = .rewind; film?.pause()
        case "next": part = .next; startNext()
        default: part = .corner; shrink()
        }
        landed(director.map { "\($0.framesPerSecond) frames a second" })
    }

    func tick(_ time: Double) {
        guard part == .chapters else { return }
        let wanted = min(2, Int(time / 0.5))
        if wanted != chapter { chapter = wanted; jump(to: Self.chapters[wanted]) }
    }

    func end() { film?.pause(); next?.pause() }
}
private extension SpeedDemo.Chapter { var time: CMTime { CMTime(seconds: start, preferredTimescale: 600) } }

// MARK: Watch together

@MainActor @Observable
final class TogetherDemo: IntroDemo {
    private(set) var paused = false
    private(set) var drift = 0.0
    private(set) var joined = false
    @ObservationIgnored let mine = Reel(clip: "clip-ski")
    @ObservationIgnored let theirs = Reel(clip: "clip-ski")
    @ObservationIgnored private let together = AVPlaybackCoordinationMedium()

    func prepare(_ director: IntroDirector) async {
        await mine?.cue(at: 0)
        await theirs?.cue(at: 0)
        if let mine, let theirs { join(mine.player, theirs.player) }
    }

    // intro:begin together
    /// Apple keeps the two players in step: whatever one does, the other does too.
    private func join(_ mine: AVPlayer, _ theirs: AVPlayer) {
        do {
            try mine.playbackCoordinator.coordinate(using: together)
            try theirs.playbackCoordinator.coordinate(using: together)
            joined = true
        } catch { joined = false }
    }

    private func play() { mine?.player.play() }
    private func pauseEveryone() { theirs?.player.pause() }
    // intro:end

    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        switch event {
        case "play": play(); if !joined { theirs?.player.play() }
        case "pause": pauseEveryone(); if !joined { mine?.player.pause() }; paused = true
        default: play(); if !joined { theirs?.player.play() }; paused = false
        }
        landed(event == "play" ? nil : String(format: "the two films are %.0f ms apart", drift))
    }

    func tick(_ time: Double) {
        guard let mine, let theirs else { return }
        drift = abs(mine.seconds - theirs.seconds) * 1000
    }

    func end() { mine?.pause(); theirs?.pause() }
}

// MARK: Live

@MainActor @Observable
final class OnAirDemo: IntroDemo {
    struct Card: Identifiable, Equatable { let id: String; let title: String; let detail: String; var live = false }
    private(set) var cards: [Card] = []
    static let highlighted = "featured-christmas-yokai"

    func prepare(_ director: IntroDirector) async {
        cards = Posters.films("row", in: director.feed).map { Card(id: $0.id, title: $0.title, detail: $0.lengthLabel) }
    }

    // intro:begin onair
    /// The live card slides in at the front. Whatever the viewer had highlighted stays highlighted.
    private func goLive() {
        let live = Card(id: "live", title: "Live from the studio", detail: "On air now", live: true)
        withAnimation(.spring(duration: 0.5)) { cards.insert(live, at: 0) }
    }
    // intro:end

    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        if event == "live" { goLive() }
        landed(nil)
    }
}

// MARK: Just ask

@MainActor @Observable
final class AskDemo: IntroDemo {
    static let request = "Play Golden Gate Glide on Channel 62"
    private(set) var words = 0
    private(set) var found: Film?
    @ObservationIgnored let preview = Reel(clip: "clip-golden-preview")
    @ObservationIgnored let film = Reel(clip: "clip-golden-open")
    @ObservationIgnored private var films: [Film] = []
    @ObservationIgnored private var spokenFrom: Double?
    @ObservationIgnored private var time = 0.0

    func prepare(_ director: IntroDirector) async {
        films = director.feed.rows.flatMap(\.films)
        await preview?.cue(at: 0)
        await film?.cue(at: 0)
    }

    // intro:begin ask
    /// Finds the film whose title is in the request.
    private func film(in request: String) -> Film? {
        films.sorted { $0.title.count > $1.title.count }
            .first(where: { request.localizedCaseInsensitiveContains($0.title) })
    }
    // intro:end

    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        switch event {
        case "preview": preview?.roll()
        case "speak": spokenFrom = time
        case "open":
            film?.roll()
            withAnimation(.snappy(duration: 0.3)) { found = film(in: Self.request) }
        default: break
        }
        landed(nil)
    }

    func tick(_ time: Double) {
        self.time = time
        guard let spokenFrom else { return }
        let count = min(Self.request.split(separator: " ").count, Int((time - spokenFrom) / 0.2) + 1)
        if count != words { words = count }
    }

    func end() { preview?.pause(); film?.pause() }
}

// MARK: Your own list

@MainActor @Observable
final class ListDemo: IntroDemo {
    enum Viewer { case sixtyTwo, half }
    private(set) var viewer = Viewer.sixtyTwo
    private(set) var lists: [Viewer: [Film]] = [:]

    func prepare(_ director: IntroDirector) async {
        lists = [.sixtyTwo: Posters.films("sixtyTwo", in: director.feed), .half: Posters.films("half", in: director.feed)]
    }

    // intro:begin list
    /// Each person on this Apple TV has their own list. Switching turns every card over.
    private func change(to next: Viewer) {
        withAnimation(.easeInOut(duration: 0.45)) { viewer = next }
    }
    // intro:end

    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        if event == "switch" { change(to: .half) }
        landed(nil)
    }
}

// MARK: Easy to read

@MainActor @Observable
final class ReadDemo: IntroDemo {
    private(set) var step = 0
    func prepare(_ director: IntroDirector) async {}
    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .snappy(duration: 0.3)) { step = ["big": 0, "bigger": 1, "toobig": 2][event] ?? step }
        landed(nil)
    }
}

// MARK: One channel

/// The end of the station's own music video, "We Like You!".
@MainActor @Observable
final class FinaleDemo: IntroDemo {
    @ObservationIgnored let reel = Reel(clip: "clip-welikeyou")
    func prepare(_ director: IntroDirector) async { await reel?.cue(at: 0) }
    func begin(_ event: String, landed: @escaping @MainActor (String?) -> Void) {
        if event == "song" { reel?.roll() }
        landed(nil)
    }
    func end() { reel?.pause() }
}

/// The small posters that ship with the app.
enum Posters {
    static func films(_ list: String, in feed: Feed) -> [Film] {
        guard let url = Bundle.main.url(forResource: "lists", withExtension: "json"), let data = try? Data(contentsOf: url),
              let ids = (try? JSONDecoder().decode([String: [String]].self, from: data))?[list] else { return [] }
        let all = Dictionary(feed.rows.flatMap(\.films).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { all[$0] }
    }
    static func image(_ id: String) -> Image { picture("poster-\(id).jpg") }
    static var testCard: Image { picture("testcard.jpg") }
    static var emptyCard: Image { picture("testcard-empty.jpg") }
    private static func picture(_ file: String) -> Image { UIImage(named: file).map(Image.init(uiImage:)) ?? Image(systemName: "film") }
}
