import CryptoKit
import Foundation
import StoreKit

/// Four calls, timed: the catalog, a film's playlist, the store's receipt and an atomic clock. Nothing is sent beyond the calls themselves.
@MainActor @Observable
final class HomeCalls {
    struct Call: Identifiable {
        let id: String
        let what: String
        var answer: String?
        var failed = false
    }

    private(set) var calls = [
        Call(id: "GitHub", what: "today's catalog"), Call(id: "Bunny", what: "a film's playlist"),
        Call(id: "Apple", what: "is this copy genuine?"), Call(id: "NIST", what: "atomic clock"),
    ]
    private(set) var clipsLine = "checking the clips."
    private(set) var checksum = ""
    private(set) var checkTime = ""
    @ObservationIgnored private var running: [Task<Void, Never>] = []

    func start(films: [Film]) {
        AtomicClock.shared.ask()
        // The first film can lie on another server, and as one big file.
        let playlist = films.map(\.stream).first { $0.host()?.hasSuffix("b-cdn.net") == true && $0.pathExtension == "m3u8" }
        running = [Task { await catalog() }, Task { await film(playlist) }, Task { await genuine() }, Task { await atomic() }, Task { await clips() }]
    }

    func stop() { running.forEach { $0.cancel() } }

    private func set(_ id: String, _ answer: String?, failed: Bool = false) {
        guard let i = calls.firstIndex(where: { $0.id == id }) else { return }
        calls[i].answer = answer ?? "no answer"
        calls[i].failed = failed || answer == nil
    }

    private func catalog() async {
        guard let (data, _, ms) = await Trip.get(FeedStore.address), let feed = await Task.detached(operation: { try? Feed(json: data) }).value else { return set("GitHub", nil) }
        set("GitHub", "\(ms) ms   \(feed.filmCount) films listed")
    }

    private func film(_ url: URL?) async {
        guard let url, let (_, reply, ms) = await Trip.get(url) else { return set("Bunny", nil) }
        // Bunny names the server that replied, for example BunnyCDN-LA1-852.
        let server = reply.value(forHTTPHeaderField: "Server")?.split(separator: "-").dropFirst().first.map(String.init) ?? ""
        set("Bunny", "\(ms) ms   from \(server.isEmpty ? "the nearest server" : server)")
    }

    private func genuine() async {
        #if targetEnvironment(simulator)
        set("Apple", "simulator copy, not from the store")
        #else
        guard let answer = try? await AppTransaction.shared else { return set("Apple", nil) }
        if case .verified = answer { set("Apple", "genuine copy") } else { set("Apple", "not from the store", failed: true) }
        #endif
    }

    private func atomic() async {
        while AtomicClock.shared.state == .asking, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
        let clock = AtomicClock.shared
        set("NIST", clock.state == .answered ? "\(Int(clock.roundTrip * 1000)) ms   you're \(Int(abs(clock.offset) * 1000)) ms off" : nil)
    }

    // intro:begin checksum
    /// Compares every film clip in the app with the checksum it was made with.
    private func clips() async {
        guard let url = Bundle.main.url(forResource: "clips", withExtension: "json"), let list = try? Data(contentsOf: url),
              let expected = try? JSONDecoder().decode([String: String].self, from: list) else { return }
        let result = await Task.detached { () -> (good: Int, first: String, ms: Double) in
            let start = CFAbsoluteTimeGetCurrent()
            var good = 0, first = ""
            for (name, sum) in expected.sorted(by: { $0.key < $1.key }) {
                guard let file = Bundle.main.url(forResource: name, withExtension: "mp4"), let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { continue }
                let real = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                if real == sum { good += 1 }
                if first.isEmpty { first = real }
            }
            return (good, first, (CFAbsoluteTimeGetCurrent() - start) * 1000)
        }.value
        // intro:end
        clipsLine = result.good == expected.count ? "\(expected.count) clips. all intact." : "\(expected.count - result.good) of \(expected.count) clips are damaged."
        checksum = "sha256 \(result.first.prefix(16))…  \(result.good)/\(expected.count) ok"
        checkTime = String(format: "%.0f ms", result.ms)
    }
}

/// Test builds can act as if there's no internet: launch with "-introOffline YES".
enum Offline {
    #if DEBUG
    static let pretend = UserDefaults.standard.bool(forKey: "introOffline")
    #else
    static let pretend = false
    #endif
}

/// One request, with Apple's own measurement of how long the answer took.
enum Trip {
    static func get(_ url: URL) async -> (Data, HTTPURLResponse, Int)? {
        if Offline.pretend { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpMethod = "GET"
        let timer = Timer()
        guard let (data, reply) = try? await URLSession.shared.data(for: request, delegate: timer),
              let http = reply as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        return (data, http, timer.milliseconds)
    }

    private final class Timer: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        var milliseconds = 0
        func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
            guard let last = metrics.transactionMetrics.last, let asked = last.requestStartDate, let answered = last.responseStartDate else { return }
            milliseconds = Int(answered.timeIntervalSince(asked) * 1000)
        }
    }
}
