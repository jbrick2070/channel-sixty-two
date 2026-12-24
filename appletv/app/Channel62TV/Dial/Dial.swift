import QuartzCore
import SwiftUI

/// What is in the air this instant. The same fields, in the same order, as Air in Bleed.metal.
struct Air { var a: Float = 0, b: Float = 0, snow: Float = 1, time: Float = 0, shapeA: Float = 1.78, shapeB: Float = 1.78, front: Float = 1, calm: Float = 0 }

/// A radio dial from 62.0 to 63.0 MHz instead of a menu. Every station is one row of films, running by the atomic clock.
/// Exactly between two stations lies a half: both films at once, a picture nobody has seen before.
@MainActor @Observable
final class Dial {
    struct Station: Sendable { let mhz: Double; let channel: Channel }
    /// Where the dial comes to rest: on a station, or on the half between this station and the next.
    enum Stop: Equatable { case station(Int), half(Int) }

    static let step = 0.1
    /// Fast enough to cross the whole dial in four seconds.
    private static let fastest = 0.26
    /// An Apple TV can't decode many films at once. The oldest one it runs on has 2 GB of memory and gets by without the neighbours.
    private static let roomy = ProcessInfo.processInfo.physicalMemory > 2_500_000_000

    let stations: [Station]
    private(set) var stop: Stop
    private(set) var awake = true           // the dial is on screen
    private(set) var silent = false         // nothing has been received here for a while
    private(set) var running = false

    // Read by the views that move; not watched for changes.
    @ObservationIgnored private(set) var mhz: Double
    @ObservationIgnored private(set) var air = Air()
    @ObservationIgnored private(set) var left = 0        // the two stations in the air: this one and the next
    @ObservationIgnored private(set) var receivers: [Int: Receiver] = [:]
    @ObservationIgnored private(set) var report = Report()

    @ObservationIgnored private var wish: Double         // where the thumb wants to be
    @ObservationIgnored private var held = false
    @ObservationIgnored private var touched = 0.0
    @ObservationIgnored private var last = 0.0
    @ObservationIgnored private var started = 0.0
    @ObservationIgnored private var quietSince = 0.0
    @ObservationIgnored private var clearSince = 0.0     // when the picture was last clear
    @ObservationIgnored private var snowed = 0.0
    @ObservationIgnored private var since: [Int: Double] = [:]
    @ObservationIgnored private var wanted: [Int: Double] = [:]
    @ObservationIgnored private var front: Float = 1
    @ObservationIgnored private let hiss = Hiss()
    @ObservationIgnored private var scouts: [Task<Void, Never>] = []
    @ObservationIgnored private var tour: [(at: Double, mhz: Double)] = []

    struct Report: Codable { var joined: [String: [Double]] = [:]; var pictures = 0, late = 0; var worst = 0.0 }

    /// Our song sits on the half that gave the channel its name. The rows of the feed line up on both sides of it.
    init?(feed: Feed) {
        stations = Self.stations(in: feed)
        guard stations.count > 1 else { return nil }
        mhz = 62.5
        wish = 62.5
        stop = .station(stations.firstIndex { $0.mhz == 62.5 } ?? 0)
        #if DEBUG
        // "-dialTour 0:62.5,8:62.55" turns the dial by itself, for tests and recordings.
        tour = (UserDefaults.standard.string(forKey: "dialTour") ?? "").split(separator: ",").compactMap {
            let pair = $0.split(separator: ":").compactMap { Double($0) }
            return pair.count == 2 ? (pair[0], pair[1]) : nil
        }
        #endif
    }

    /// Two make a dial. A smaller catalog has none.
    static func stations(in feed: Feed) -> [Station] {
        var rows = Channel.all(in: feed)
        let song = feed.rows.flatMap(\.films).first { $0.id == Feed.ourSong && ($0.seconds ?? 0) > 0 }
        guard let middle = song.map({ Channel(number: 0, title: "We Like You!", films: [$0]) }) ?? rows.first else { return [] }
        if song == nil { rows.removeFirst() }
        var places = [Station(mhz: 62.5, channel: middle)]
        for (i, row) in rows.prefix(10).enumerated() { places.append(Station(mhz: 62.5 + Double(i / 2 + 1) * (i % 2 == 0 ? step : -step), channel: row)) }
        return places.sorted { $0.mhz < $1.mhz }
    }

    // MARK: The hand

    func start(calm: Bool) {
        guard !running else { return }
        running = true
        air.calm = calm ? 1 : 0
        AtomicClock.shared.ask()
        UIApplication.shared.isIdleTimerDisabled = true
        hiss.start()
        let now = CACurrentMediaTime()
        if started == 0 { started = now }
        (last, touched, quietSince, clearSince) = (now, now, now, now)
        scouts = stations.indices.compactMap { onNow($0)?.film.stream }.map { stream in Task { await Receiver.scout(stream) } }
    }

    func stopReceiving() {
        guard running else { return }
        running = false
        held = false
        awake = false
        UIApplication.shared.isIdleTimerDisabled = false
        hiss.stop()
        scouts.forEach { $0.cancel() }
        receivers.values.forEach { $0.close() }
        receivers = [:]
        since = [:]
        air.snow = 1
        save()
    }

    /// Reduce Motion, which can change at any time.
    func still(_ calm: Bool) { air.calm = calm ? 1 : 0 }

    /// Test builds write down what they measured.
    private func save() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "dialLog"), let data = try? JSONEncoder().encode(report) { try? data.write(to: URL.cachesDirectory.appending(path: "dial-log.json")) }
        #endif
    }

    func hold() { held = true; wake() }
    func turn(by points: Double) { wish = inside(wish + points / 7000); wake() }
    func release(speed points: Double) { wish = inside(wish + points / 7000 * 0.12); held = false; wake() }
    /// One press: the next stop, a half or a station.
    func press(_ direction: Double) { wish = inside(nearestStop(wish) + direction * Self.step / 2); wake() }
    /// On a half, a click changes which film is in front.
    func swap() { front = 1 - front; wake() }
    var inFront: Film? { if case .half(let i) = chosen { onNow(front == 1 ? i : i + 1)?.film } else { nil } }
    func wake() { touched = CACurrentMediaTime(); if !awake { awake = true } }

    private func inside(_ mhz: Double) -> Double { min(stations.last!.mhz, max(stations[0].mhz, mhz)) }
    private func nearestStop(_ mhz: Double) -> Double { (mhz / (Self.step / 2)).rounded() * Self.step / 2 }

    // MARK: Every frame

    // intro:begin dial
    /// Turns the dial a little, then works out what an old set would receive there.
    func tick(_ now: Double) {
        let passed = min(0.1, max(0, now - last))
        last = now
        if let next = tour.first, now - started >= next.at { tour.removeFirst(); wish = inside(next.mhz); wake() }
        if !held, now - touched > 0.25 { wish = inside(nearestStop(wish)) }      // the set pulls itself onto a stop
        mhz += max(-Self.fastest, min(Self.fastest, (wish - mhz) * 7)) * passed
        if abs(wish - mhz) < 0.0003 { mhz = wish }

        let place = (mhz - stations[0].mhz) / Self.step
        left = min(max(0, Int(place)), stations.count - 2)
        let between = smooth(0.1, 0.9, place - Double(left))
        let lost = abs((place * 2).rounded() - place * 2) * 2                    // 0 on a stop, 1 halfway to the next
        let one = receivers[left]?.strength(now) ?? 0, two = receivers[left + 1]?.strength(now) ?? 0
        air.a = Float((1 - between) * one)
        air.b = Float(between * two)
        // Snow comes quickly, stays for half a second and goes slowly, so turning the dial can't make the picture flash.
        let snow = max(smooth(0.25, 0.85, lost), 1 - Double(air.a + air.b))
        if snow > Double(air.snow) + 0.02 { snowed = now }
        air.snow += Float(max(now - snowed < 0.5 ? 0 : -passed / 0.45, min(passed / 0.12, snow - Double(air.snow))))
        // intro:end
        air.front += max(-Float(passed) * 2, min(Float(passed) * 2, front - air.front))
        air.time = Float((now - started).truncatingRemainder(dividingBy: 3600))

        let clear = 1 - 0.85 * air.snow
        // Where two films play, the one in front is the louder one.
        let both = 0.55 * min(1, 2 * min(air.a, air.b)), first = pow(air.a, 0.6) * clear * (1 - both * (1 - air.front)), second = pow(air.b, 0.6) * clear * (1 - both * air.front)
        receivers.forEach { $1.play(at: $0 == left ? first : $0 == left + 1 ? second : 0) }
        if air.a + air.b > 0.05 { quietSince = now }
        if air.snow < 0.3 { clearSince = now }
        hiss.set(level: air.snow * (now - clearSince > 4 ? 0.25 : 1), whistle: Float(lost))
        words(place, now)
        receive(now)
        report.pictures += 1
        if passed > 0.025 { report.late += 1 }
        report.worst = max(report.worst, passed)
    }

    private static func stop(at place: Double) -> Stop {
        let halves = Int((place * 2).rounded())
        return halves % 2 == 0 ? .station(halves / 2) : .half(halves / 2)
    }

    /// The stop the thumb has chosen. The needle may still be on its way there.
    var chosen: Stop { Self.stop(at: (wish - stations[0].mhz) / Self.step) }

    /// What the views show, changed only when it's really different.
    private func words(_ place: Double, _ now: Double) {
        let here = Self.stop(at: place)
        if here != stop { stop = here }
        let seen = held || now - touched < 5
        if seen != awake { awake = seen }
        let nothing = now - quietSince > 8
        if nothing != silent {
            silent = nothing
            UIApplication.shared.isIdleTimerDisabled = !nothing      // with nothing to watch, the screen saver may come
        }
    }

    /// Opens the stations around the dial and closes those left behind. The snow hides the loading, as it always did.
    private func receive(_ now: Double) {
        // Only what the dial is heading for. Stations it passes on the way aren't worth a request.
        let goal = (wish - stations[0].mhz) / Self.step, here = Int(goal.rounded()), onStation = abs(goal - Double(here)) < 0.05
        var near: Set<Int> = onStation ? [here] : [Int(goal), Int(goal) + 1]
        if onStation, Self.roomy, now - touched < 120 { near.formUnion([here - 1, here + 1]) }      // ready for the next turn
        for i in stations.indices {
            if near.contains(i) {
                wanted[i] = now
                let from = since[i] ?? now
                since[i] = from
                if receivers[i] == nil, now - from > 0.15 { open(i, near) }
            } else {
                since[i] = nil
                if receivers[i] != nil, now - (wanted[i] ?? 0) > 5 { shut(i) }
            }
            let shown = i == left && air.a > 0 || i == left + 1 && air.b > 0
            receivers[i]?.tick(now, size: onStation && i == here ? 1080 : shown || !onStation ? 720 : 360, shown: shown)
        }
    }

    private func open(_ i: Int, _ near: Set<Int>) {
        if receivers.count >= (Self.roomy ? 4 : 3), let oldest = receivers.keys.filter({ !near.contains($0) }).min(by: { (wanted[$0] ?? 0) < (wanted[$1] ?? 0) }) { shut(oldest) }
        let receiver = Receiver(channel: stations[i].channel), name = String(format: "%.1f", stations[i].mhz)
        receivers[i] = receiver
        receiver.tune { [weak self] steps in self?.report.joined[name] = steps; self?.save() }
    }

    private func shut(_ i: Int) { receivers[i]?.close(); receivers[i] = nil }

    private func smooth(_ from: Double, _ to: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    // MARK: For the views

    func onNow(_ i: Int) -> Channel.OnNow? { stations.indices.contains(i) ? stations[i].channel.onNow(at: AtomicClock.shared.now) : nil }

    /// "On air now, 3:12 of 8:40"
    func onAir(_ i: Int) -> String {
        func clock(_ seconds: Double) -> String { Duration.seconds(seconds.rounded()).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond)) }
        return onNow(i).map { String(localized: "On air now, \(clock($0.position)) of \(clock($0.film.seconds ?? 0))") } ?? ""
    }

    /// For VoiceOver, on every turn: only the station and the film.
    var spoken: String {
        let what = switch chosen {
        case .station(let i): [Words.of(stations[i].channel.title), onNow(i)?.film.title ?? ""]
        case .half(let i): [String(localized: "Two films at once: \(onNow(i)?.film.title ?? "") and \(onNow(i + 1)?.film.title ?? "")")]
        }
        return (what + (silent ? [String(localized: "No signal")] : [])).joined(separator: ". ")
    }
    /// Its name for VoiceOver, said when the dial opens.
    var spokenName: String { String(localized: "Dial") + " " + Words.megahertz(nearestStop(wish)) }
}
