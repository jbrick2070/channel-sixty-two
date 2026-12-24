import Foundation

/// Searches every caption line on the channel, in every language.
final class CaptionIndex: @unchecked Sendable {
    struct Hit: Identifiable, Hashable, Sendable {
        let id: Int
        let filmID: String
        let filmTitle: String
        let language: String
        let start: Double
        let text: String
    }

    private struct File: Decodable {
        struct FilmName: Decodable { let id: String; let title: String }
        let films: [FilmName]
        let lines: [Line]
    }
    private struct Line: Decodable {
        let film: Int, language: String, start: Double, text: String
        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            film = try row.decode(Int.self)
            language = try row.decode(String.self)
            start = try row.decode(Double.self) / 1000
            text = try row.decode(String.self)
        }
    }

    private let file: File
    /// All lines in one block of plain text, so a search is a single pass over memory.
    private let haystack: [UInt8]
    private let starts: [Int]

    var lineCount: Int { file.lines.count }

    init?(resource: String = "captions") {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        self.file = file
        var bytes: [UInt8] = [], starts: [Int] = []
        bytes.reserveCapacity(data.count)
        starts.reserveCapacity(file.lines.count)
        for line in file.lines {
            starts.append(bytes.count)
            bytes.append(contentsOf: Self.plain(line.text).utf8)
            bytes.append(10)
        }
        haystack = bytes
        self.starts = starts
    }

    /// Lower case, without accents, so "cafe" finds "Café".
    static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    // intro:begin search
    /// Finds every caption line that contains the words, with the second it is said.
    func search(_ words: String, limit: Int = 50) -> (count: Int, hits: [Hit]) {
        let needle = Array(Self.plain(words).utf8)
        guard needle.count > 1 else { return (0, []) }
        var count = 0, hits: [Hit] = []
        haystack.withUnsafeBytes { block in
            var from = 0
            while let found = memmem(block.baseAddress! + from, block.count - from, needle, needle.count) {
                let line = self.line(at: found - UnsafeMutableRawPointer(mutating: block.baseAddress!))
                count += 1
                if hits.count < limit { hits.append(self.hit(line)) }
                from = line + 1 < starts.count ? starts[line + 1] : block.count
                if from >= block.count { break }
            }
        }
        return (count, hits)
    }
    // intro:end

    /// All lines of one film in the first of these languages it has, or in its own.
    func lines(of films: Set<String>, languages: [String]) -> [(start: Double, text: String)] {
        let mine = file.lines.filter { films.contains(file.films[$0.film].id) }, has = Set(mine.map(\.language))
        guard let language = languages.first(where: has.contains) ?? mine.first?.language else { return [] }
        return mine.filter { $0.language == language }.map { ($0.start, $0.text) }.sorted { $0.0 < $1.0 }
    }

    private func line(at offset: Int) -> Int {
        var low = 0, high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= offset { low = middle } else { high = middle - 1 }
        }
        return low
    }

    private func hit(_ i: Int) -> Hit {
        let line = file.lines[i], film = file.films[line.film]
        return Hit(id: i, filmID: film.id, filmTitle: film.title, language: line.language, start: line.start, text: line.text)
    }
}
