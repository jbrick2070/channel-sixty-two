import Foundation

/// One film. Everything the feed might leave out is optional, and unknown fields are ignored.
struct Film: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let summary: String
    let language: String
    let category: String
    let stream: URL
    let poster: URL?
    let lengthLabel: String
    let seconds: Double?
    let captions: [CaptionTrack]
    var captionLanguages: [String] { captions.map(\.code) }
    /// The feed says so at the start of the description.
    var flashes: Bool { summary.hasPrefix("Contains flashing light") }
}

/// One caption file of a film.
struct CaptionTrack: Hashable, Sendable {
    let url: URL
    let label: String
    /// The feed calls both kinds of written Chinese the same. The file's name tells them apart.
    var code: String { url.deletingPathExtension().lastPathComponent }
    /// The language's official short name, as Apple's player wants it.
    var tag: String { ["zh": "zh-Hans", "zht": "zh-Hant"][code] ?? (code == "es" && label.contains("(MX)") ? "es-MX" : code) }
}

struct FilmRow: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let films: [Film]
}

struct Feed: Equatable, Sendable {
    let rows: [FilmRow]

    var filmCount: Int { rows.reduce(0) { $0 + $1.films.count } }
    var captionLanguageCount: Int {
        // Both Chinese scripts, and both kinds of Spanish, count as one language each.
        Set(rows.flatMap(\.films).flatMap(\.captionLanguages).map { $0 == "zht" ? "zh" : String($0.prefix(2)) }).count
    }

    // intro:begin feed
    /// Reads the feed item by item. One bad entry is skipped; the rest still loads.
    init(json data: Data) throws {
        let raw = try JSONDecoder().decode(RawFeed.self, from: data)
        let all = (raw.sections ?? []).compactMap(\.value).flatMap { $0.rows ?? [] }.compactMap(\.value).compactMap { row -> FilmRow? in
            let films = (row.items ?? []).compactMap(\.value).compactMap(Film.init(raw:))
            return films.isEmpty ? nil : FilmRow(id: row.id, title: row.title, films: films)
        }
        rows = Self.withOurSongFirst(all)
    }
    // intro:end

    /// Not on Apple TV for now. The feed can change that for any film,
    /// without a new version of the app: "appleTV": true shows it, "appleTV": false hides it.
    static let waiting: Set<String> = ["otr-wotw-1938", "otr-earthsearch-ep1", "otr-making-of-earthsearch", "otr-buck-rogers-1939"]

    /// "Channel Sixty-Two (We Like You!)", the station's own music video.
    static let ourSong = "ch62-we-like-you"

    /// It's always the very first film, whatever the feed adds or reorders later.
    private static func withOurSongFirst(_ rows: [FilmRow]) -> [FilmRow] {
        guard let first = rows.first, let song = rows.flatMap(\.films).first(where: { $0.id == ourSong }) else { return rows }
        let films = [song] + first.films.filter { $0.id != ourSong }
        return [FilmRow(id: first.id, title: first.title, films: films)] + rows.dropFirst()
    }

    static func bundled() -> Feed? {
        guard let url = Bundle.main.url(forResource: "feed", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? Feed(json: data)
    }
}

private extension Film {
    init?(raw: RawItem) {
        // "pkg:/" addresses exist only inside the Roku package, and some titles are played with a Roku's remote.
        guard raw.appleTV ?? !Feed.waiting.contains(raw.id), raw.playAlong != true, raw.liveShow != true, let stream = raw.streamUrl.flatMap(URL.init(string:)), stream.scheme == "https",
              let title = raw.title, !title.isEmpty else { return nil }
        self.init(
            id: raw.id, title: title, summary: raw.description ?? "", language: raw.language ?? "",
            category: raw.category ?? "", stream: stream,
            poster: raw.posterUrl.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil },
            lengthLabel: raw.durationLabel ?? "",
            // From the feed alone, so every Apple TV's dial is at the same second. The label is right to the second.
            seconds: raw.durationSeconds ?? raw.durationLabel.flatMap(Self.seconds),
            captions: (raw.subtitleTracks ?? []).compactMap(\.value).compactMap { track in
                track.url.flatMap(URL.init(string:)).map { CaptionTrack(url: $0, label: track.label ?? "") }
            }
        )
    }

    /// "1:02:03" or "4:05"
    static func seconds(_ label: String) -> Double? {
        let parts = label.split(separator: ":", omittingEmptySubsequences: false).map { Double($0) }
        guard (2...3).contains(parts.count), !parts.contains(nil) else { return nil }
        let length = parts.reduce(0) { $0 * 60 + $1! }
        return length > 0 ? length : nil
    }
}

private struct RawFeed: Decodable { let sections: [Skippable<RawSection>]? }
private struct RawSection: Decodable { let rows: [Skippable<RawRow>]? }
private struct RawRow: Decodable { let id: String; let title: String; let items: [Skippable<RawItem>]? }
private struct RawTrack: Decodable { let url, label: String? }
private struct RawItem: Decodable {
    let id: String
    let title, description, language, category, streamUrl, posterUrl, durationLabel: String?
    let durationSeconds: Double?
    let playAlong, liveShow, appleTV: Bool?
    let subtitleTracks: [Skippable<RawTrack>]?
}

/// Turns a value that can't be read into nil instead of failing the whole list.
struct Skippable<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}
