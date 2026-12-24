import Foundation

/// A row of films that never stops. What's on follows from the clock alone, so every
/// Apple TV shows the same second and no server is needed.
struct Channel: Identifiable, Sendable {
    let number: Int
    let title: String
    let films: [Film]
    var id: Int { number }

    struct OnNow: Sendable { let film: Film; let position: Double }

    /// Every row with at least half an hour of film becomes a channel.
    static func all(in feed: Feed) -> [Channel] {
        feed.rows
            .map { row in (row.title, row.films.filter { ($0.seconds ?? 0) > 0 }) }
            .filter { _, films in films.reduce(0) { $0 + ($1.seconds ?? 0) } >= 30 * 60 }
            .enumerated()
            .map { Channel(number: $0.offset + 1, title: $0.element.0, films: $0.element.1) }
    }

    // intro:begin channels
    /// Midnight UTC, January 1, 2027. The station's first second.
    static let signOn = Date(timeIntervalSince1970: 1_798_761_600)

    func onNow(at date: Date) -> OnNow? {
        let total = films.reduce(0) { $0 + ($1.seconds ?? 0) }
        guard total > 0 else { return nil }
        var position = date.timeIntervalSince(Self.signOn).truncatingRemainder(dividingBy: total)
        if position < 0 { position += total }
        for film in films {
            let length = film.seconds ?? 0
            if position < length { return OnNow(film: film, position: position) }
            position -= length
        }
        return OnNow(film: films[0], position: 0)      // rounding, right at the end
    }
    // intro:end
}
