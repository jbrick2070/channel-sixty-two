import Foundation

/// The catalog on screen. The app starts with the last one it read, or the one it came with, and asks the web for a newer one.
@MainActor @Observable
final class FeedStore {
    static let shared = FeedStore()
    nonisolated static let address = URL(string: "https://jbrick2070.github.io/channel-sixty-two/feed-v2.json")!
    /// One for each version of the app, so an update never starts with a list that's older than its own. tvOS may delete it when space is short.
    private nonisolated static let saved = URL.cachesDirectory.appending(path: "feed-\(["CFBundleShortVersionString", "CFBundleVersion"].map { "\(Bundle.main.infoDictionary?[$0] ?? "")" }.joined(separator: "-")).json")

    /// The one in the app. It fits the intro's posters and clips, whatever happens to the public one.
    let own = Feed.bundled()
    private(set) var feed: Feed?
    /// While somebody watches something or looks through the rows, a new catalog waits.
    @ObservationIgnored var busy = false { didSet { if !busy, let next { show(next) } } }
    @ObservationIgnored private var next: Feed?
    /// Also a catalog that's still waiting. The intro's dial uses it, so a film that was taken off the channel isn't shown there either.
    var latest: Feed? { next ?? feed }
    @ObservationIgnored private var asked = Date.distantPast

    private init() {
        feed = own
        if !Offline.pretend, let data = try? Data(contentsOf: Self.saved), let last = Self.read(data) { feed = last }
    }

    /// Asks at the start, whenever the app comes back, and every ten minutes, but never twice in a minute. False if there was no answer.
    func refresh() async -> Bool {
        guard !Offline.pretend, abs(asked.timeIntervalSinceNow) > 60 else { return true }
        asked = .now
        guard let new = await Self.load() else {
            asked = .distantPast
            return false
        }
        if busy { next = new } else { show(new) }
        return true
    }

    /// Away from the main thread, which may be drawing the intro.
    private nonisolated static func load() async -> Feed? {
        await Task.detached {
            // URLSession remembers the last answer. If nothing changed, GitHub only says so.
            guard let (data, reply) = try? await URLSession.shared.data(from: address), (reply as? HTTPURLResponse)?.statusCode == 200, let new = read(data) else { return nil }
            try? data.write(to: saved, options: .atomic)
            return new
        }.value
    }

    /// Nothing for a page that isn't a catalog, or an empty one. The last good one stays.
    private nonisolated static func read(_ data: Data) -> Feed? {
        guard let feed = try? Feed(json: data), feed.filmCount > 0 else { return nil }
        return feed
    }

    private func show(_ new: Feed) {
        next = nil
        if new != feed { feed = new }
    }
}
