import AVFoundation
import Synchronization

/// One station being received: the film that's on, at the second the atomic clock says.
@MainActor
final class Receiver {
    let channel: Channel
    private(set) var picture: CVPixelBuffer?
    private var air: Reception?, next: Reception?      // the film that's on, and the one after it
    private var trying: Reception?                     // the one being loaded
    private var work: Task<Void, Never>?, preparing: Task<Void, Never>?
    private var joining = false
    private var change = Double.infinity         // when the next film has its turn
    private var arrived = 0.0                    // when pictures began to come in
    private var newest = 0.0                     // when the last one did
    private var stalled = 0.0                    // since when it has been waiting for more film
    private var checked = 0.0
    private var size = 0
    private var steps: [Double] = []             // when it was asked, ready, sought and rolling

    init(channel: Channel) { self.channel = channel }

    var film: Film? { air?.film }
    var seconds: Double { air?.seconds ?? 0 }
    func play(at volume: Float) { air?.player.volume = volume }

    /// Where the pieces of each film are, in its smallest size. A streamed film is cut into pieces of about four seconds.
    private static var pieces: [URL: [(start: Double, url: URL)]] = [:]

    /// Asks for a film's two small text files ahead of time, and for the three pieces from this second on, all at once.
    /// A film nobody watched lately takes the server 1.5 s for each piece, and the player asks for one after the other.
    static func scout(_ stream: URL, at seconds: Double? = nil) async {
        guard !Offline.pretend, stream.pathExtension == "m3u8" else { return }
        if pieces[stream] == nil {
            guard let size = size(in: await lines(of: stream)), let list = URL(string: size, relativeTo: stream)?.absoluteURL else { return }
            var found: [(start: Double, url: URL)] = [], start = 0.0, length = 0.0
            for line in await lines(of: list) {
                if line.hasPrefix("#EXTINF:") { length = Double(line.dropFirst(8).prefix { $0 != "," }) ?? 0 }
                if !line.hasPrefix("#"), let url = URL(string: line, relativeTo: list)?.absoluteURL { found.append((start, url)); start += length }
            }
            if !found.isEmpty { pieces[stream] = found }
        }
        guard let seconds, let all = pieces[stream], let here = all.lastIndex(where: { $0.start <= seconds }) else { return }
        await withTaskGroup(of: Void.self) { group in
            for piece in all[here...].prefix(3) { group.addTask { _ = try? await URLSession.shared.data(from: piece.url) } }
        }
    }

    /// The size the player will start with: the first one that fits `limit(360)`.
    private static func size(in list: [String]) -> String? {
        let sizes = zip(list, list.dropFirst()).filter { $0.0.hasPrefix("#EXT-X-STREAM-INF") }
        func fits(_ line: String) -> Bool {
            guard let speed = line.firstMatch(of: /[:,]BANDWIDTH=(\d+)/), let shape = line.firstMatch(of: /RESOLUTION=(\d+)x(\d+)/) else { return false }
            return Int(speed.1)! <= 1_500_000 && Int(shape.1)! <= 640 && Int(shape.2)! <= 360
        }
        return (sizes.first { fits($0.0) } ?? sizes.first)?.1
    }

    /// Nothing if the answer isn't a playlist, such as an error page.
    private static func lines(of url: URL) async -> [String] {
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return [] }
        let lines = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init)
        return lines.first == "#EXTM3U" ? lines : []
    }

    private func onNow(in seconds: Double = 0) -> Channel.OnNow? { channel.onNow(at: AtomicClock.shared.now.addingTimeInterval(seconds)) }

    /// Joins the film that's on. Keeps trying while there's no signal, less and less often. A film that's still playing plays on until then.
    func tune(joined: @escaping @MainActor ([Double]) -> Void = { _ in }) {
        work?.cancel()
        preparing?.cancel()
        next?.close()
        trying?.close()
        (next, trying, change, joining) = (nil, nil, .infinity, true)
        work = Task {
            steps = [CACurrentMediaTime()]
            var wait = 1.0
            while !Task.isCancelled {
                if await join() { return joined(steps.dropFirst().map { $0 - steps[0] }) }
                try? await Task.sleep(for: .seconds(wait))
                wait = min(20, wait * 2)
            }
        }
    }

    private func join() async -> Bool {
        guard let on = onNow(in: 1.5) else { return false }
        let new = Reception(on.film, at: on.position, quick: true), scout = Task { await Self.scout(on.film.stream, at: on.position) }
        new.limit(360)      // tick() asks for more once it plays
        // A seek without internet can wait forever. Taking the film away ends it.
        let limit = Task { try await Task.sleep(for: .seconds(15)); new.close() }
        trying = new
        defer { limit.cancel(); scout.cancel(); if air !== new { new.close() }; if trying === new { trying = nil } }
        guard await new.load() else { return false }
        // Two seconds of film before it starts. With less, a slow line empties it at once and the picture is gone again.
        for _ in 0..<50 {
            guard let now = onNow(), new.here, !Task.isCancelled else { return false }
            // In the last second of a film it's already loading the next one, and waits for its turn.
            if now.film.id == on.film.id, new.ahead(of: now.position) > min(2, (now.film.seconds ?? 0) - now.position - 1) { break }
            try? await Task.sleep(for: .milliseconds(50))
        }
        steps.append(CACurrentMediaTime())
        for _ in 0..<3 {
            guard let then = onNow(in: 0.6), then.film.id == on.film.id, await new.wait(at: then.position), !Task.isCancelled else { return false }
            steps.append(CACurrentMediaTime())
            // It stands on a picture a moment ahead and starts when the clock gets there. If loading took longer, it steps ahead.
            guard let start = onNow(in: 0.05), start.film.id == on.film.id else { return false }
            let early = then.position - start.position
            guard early > -3 else { continue }
            if early > 0 { put(new, from: then.position, after: early + 0.05) } else { put(new, from: start.position) }
            steps.append(CACurrentMediaTime())
            return true
        }
        return false
    }

    private func put(_ new: Reception, from seconds: Double, after moment: Double = 0.05) {
        new.roll(from: seconds, after: moment)
        air?.close()
        air = new
        if next === new { next = nil }
        (change, stalled, size, joining) = (.infinity, 0, 0, false)
    }

    /// Fades in with the first picture, so a station never pops up. When no new pictures come for a second, it fades away again.
    func strength(_ now: Double) -> Double { arrived == 0 ? 0 : max(0, min(1, (now - arrived) / 0.4, 1 - (now - newest - 1) / 0.4)) }

    /// Follows the schedule, and asks for no more picture than can be seen.
    func tick(_ now: Double, size wanted: Int, shown: Bool) {
        guard let air, !joining else { return }
        air.relax(now)
        if size != wanted { size = wanted; air.limit(wanted) }
        if now >= change {
            // The next film is waiting on its first picture, so it starts without a gap.
            if let next, next.waiting, let on = onNow(in: 0.05), on.film.id == next.film.id, on.position < 10 { put(next, from: on.position) } else if now > change + 4 { tune() }
            return
        }
        guard now - checked > 1, let on = onNow() else { return }
        checked = now
        if on.film.id != air.film.id || air.failed { return tune() }
        if air.player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
            // A slow line gets a moment. After that, join again at the second that's on.
            if stalled == 0 { stalled = now }
            if now - stalled > 15 { stalled = 0; tune() }
            return
        }
        stalled = 0
        // The same film from the start, or one that fell behind. A film that's shorter than the feed says just waits for the next.
        let early = air.ended && on.position > air.seconds
        if abs(on.position - air.seconds) > 2.5, !early { return tune() }
        let left = (on.film.seconds ?? 0) - on.position
        if shown, next == nil, left < 15, let after = onNow(in: left + 0.5) {
            change = now + left
            let new = Reception(after.film, at: 0, quick: false)
            new.limit(wanted)
            next = new
            preparing = Task { if await new.load() { _ = await new.wait(at: 0) } }
        }
    }

    /// The film's newest picture. Returns true if it changed.
    func look(_ now: Double) -> Bool {
        guard let new = air?.picture(now) else { return false }
        picture = new
        if now - newest > 1.4 { arrived = now }
        newest = now
        return true
    }

    func close() {
        work?.cancel()
        preparing?.cancel()
        air?.close()
        next?.close()
        trying?.close()
        (air, next, trying) = (nil, nil, nil)
    }
}

/// One film in a player of its own, ready to start at an exact second.
@MainActor
private final class Reception {
    let film: Film
    let player = AVPlayer()
    private let item: AVPlayerItem
    private let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true])
    private(set) var waiting = false            // loaded, and standing on its first picture
    private var rolling = 0.0

    /// `quick` starts with the smallest picture: it's there sooner, and the snow hides it.
    init(_ film: Film, at seconds: Double, quick: Bool) {
        self.film = film
        item = AVPlayerItem(url: Offline.pretend ? URL(string: "https://offline.invalid/playlist.m3u8")! : film.stream)
        item.preferredForwardBufferDuration = 8
        item.startsOnFirstEligibleVariant = quick
        item.add(output)
        item.seek(to: Self.time(seconds), completionHandler: nil)      // so it never loads the film's beginning
        player.volume = 0
        player.appliesMediaSelectionCriteriaAutomatically = false
        player.automaticallyWaitsToMinimizeStalling = false            // needed for a start at an exact time
        player.replaceCurrentItem(with: item)
    }

    private static func time(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 600) }

    var seconds: Double { player.currentTime().seconds }
    var here: Bool { player.currentItem != nil }
    func ahead(of seconds: Double) -> Double {
        item.loadedTimeRanges.map(\.timeRangeValue).first { $0.end.seconds > seconds && $0.start.seconds < seconds + 1 }.map { $0.end.seconds - seconds } ?? 0
    }
    var failed: Bool { item.status == .failed }
    var ended: Bool { item.duration.isNumeric && seconds > item.duration.seconds - 0.3 }

    func load() async -> Bool {
        while item.status != .readyToPlay || player.status != .readyToPlay {
            if Task.isCancelled || failed || player.currentItem == nil { return false }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    func wait(at seconds: Double) async -> Bool {
        waiting = false
        await player.seek(to: Self.time(seconds), toleranceBefore: .zero, toleranceAfter: .zero)
        guard !Task.isCancelled, player.currentItem != nil else { return false }
        waiting = await player.preroll(atRate: 1)
        return waiting
    }

    func roll(from seconds: Double, after moment: Double) {
        rolling = CACurrentMediaTime() + moment
        player.setRate(1, time: Self.time(seconds), atHostTime: CMTime(seconds: rolling, preferredTimescale: 1_000_000))
    }

    /// Once it's playing, a slow line may pause it, and it goes on by itself.
    func relax(_ now: Double) { if now > rolling + 0.1, !player.automaticallyWaitsToMinimizeStalling { player.automaticallyWaitsToMinimizeStalling = true } }

    func limit(_ height: Int) {
        item.preferredMaximumResolution = CGSize(width: height * 16 / 9, height: height)
        item.preferredPeakBitRate = height < 720 ? 1_500_000 : 0
    }

    func picture(_ now: Double) -> CVPixelBuffer? {
        let time = output.itemTime(forHostTime: now)
        return output.hasNewPixelBuffer(forItemTime: time) ? output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) : nil
    }

    func close() { player.pause(); player.replaceCurrentItem(with: nil) }
}

/// The sound between the stations: soft noise, and the whistle that bends as you come closer.
final class Hiss: @unchecked Sendable {      // only used on the main thread, apart from the knobs
    private final class Knobs: Sendable { let level = Atomic<UInt32>(0), whistle = Atomic<UInt32>(0) }
    private let engine = AVAudioEngine(), knobs = Knobs()
    private var node: AVAudioSourceNode?, on = false, watcher: (any NSObjectProtocol)?

    deinit { watcher.map(NotificationCenter.default.removeObserver) }

    func start() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        if node == nil, let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1) {
            let knobs = knobs
            var seed: UInt32 = 0x62_62_62, level: Float = 0, bend: Float = 0, soft: Float = 0, phase: Float = 0
            let source = AVAudioSourceNode(format: format) { _, _, count, buffers in
                let wanted = Float(bitPattern: knobs.level.load(ordering: .relaxed)), whistle = Float(bitPattern: knobs.whistle.load(ordering: .relaxed))
                guard let out = UnsafeMutableAudioBufferListPointer(buffers)[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                for i in 0..<Int(count) {
                    level += (wanted - level) * 0.0005
                    bend += (whistle - bend) * 0.0005
                    seed = seed &* 1_664_525 &+ 1_013_904_223
                    soft += (Float(seed >> 8) / 8_388_608 - 1 - soft) * 0.35
                    phase += (180 + bend * 1500) / 48_000
                    phase -= phase.rounded(.down)
                    out[i] = level * (soft * 0.05 + sin(phase * 2 * .pi) * 0.006 * bend * (1 - bend) * 4)
                }
                return noErr
            }
            engine.attach(source)
            engine.connect(source, to: engine.mainMixerNode, format: format)
            node = source
        }
        on = true
        if node != nil { try? engine.start() }
        // The engine stops by itself when the sound moves to other speakers or headphones.
        watcher = watcher ?? NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            if let self, on, node != nil { try? engine.start() }
        }
    }

    func set(level: Float, whistle: Float) {
        knobs.level.store(level.bitPattern, ordering: .relaxed)
        knobs.whistle.store(whistle.bitPattern, ordering: .relaxed)
    }

    func stop() { on = false; set(level: 0, whistle: 0); engine.stop() }
}
