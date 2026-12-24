import Foundation
import Network

/// Gives Apple's player the captions.
///
/// The player only offers captions that are named in a film's playlist, and Bunny's playlists name none. So the app
/// writes its own: the pictures are at Bunny, the captions are here. The player has to fetch it from a web address,
/// and this is that address: a tiny web server inside the app that only this Apple TV can reach (127.0.0.1).
actor CaptionServer {
    static let shared = CaptionServer()
    /// Where the first picture of every Bunny film is, in seconds. Measured for all 144 on 2026-12-23: 1.433 to 1.442.
    private static let firstPicture = 1.4375

    private struct Show { let film: Film; let playlist: String }
    private var shows: [String: Show] = [:]
    private var listener: NWListener?
    private var opening: Task<NWEndpoint.Port?, Never>?
    private var port = NWEndpoint.Port.any
    private let queue = DispatchQueue(label: "captions")

    /// An address where this film has its captions. Nothing if it has none, or can't get them: then play it as it is.
    func playlist(for film: Film) async -> URL? {
        guard !film.captions.isEmpty, film.stream.pathExtension == "m3u8",
              let text = await Self.text(at: film.stream), let list = Self.playlist(text, for: film), let port = await open() else { return nil }
        let name = String(film.stream.hashValue.magnitude)
        shows[name] = Show(film: film, playlist: list)
        return URL(string: "http://127.0.0.1:\(port.rawValue)/\(name)/film.m3u8")
    }

    /// Every line of one caption file. Nothing if it can't be had right now.
    static func lines(of track: CaptionTrack) async -> [CaptionLine]? { await text(at: track.url).map(CaptionFile.read) }

    /// tvOS can shut the server down while the app sleeps. A paused film still knows the old address, so it comes back at the same one.
    func wake() async {
        guard opening == nil, let old = listener, let door = URL(string: "http://127.0.0.1:\(port.rawValue)/") else { return }
        if (try? await URLSession.shared.data(for: URLRequest(url: door, timeoutInterval: 2))) != nil { return }      // still there
        guard opening == nil, listener === old else { return }
        old.cancel()
        listener = nil
        _ = await open()
    }

    // MARK: The playlists

    /// Bunny's own list of picture sizes, line by line, with the captions added.
    static func playlist(_ text: String, for film: Film) -> String? {
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard lines.first?.hasSuffix("#EXTM3U") == true, !text.contains("TYPE=SUBTITLES") else { return nil }
        var extra: [String] = [], more = #",SUBTITLES="captions""#
        // With the spoken language named, the player turns the captions on by itself for anyone who speaks another one.
        // A film with sound tracks of its own names them itself.
        if !text.contains("TYPE=AUDIO"), let spoken = spoken(film.language) {
            extra.append(#"#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="sound",NAME="\#(quoted(film.language))",LANGUAGE="\#(spoken)",DEFAULT=YES,AUTOSELECT=YES"#)
            more += #",AUDIO="sound""#
        }
        // No accessibility mark on the captions: Apple's player would show an SDH badge, and that promises sounds that aren't in them.
        for track in film.captions {
            extra.append(#"#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="captions",NAME="\#(quoted(track.label.isEmpty ? track.code : track.label))",LANGUAGE="\#(track.tag)",DEFAULT=NO,AUTOSELECT=YES,FORCED=NO,URI="\#(track.code).m3u8""#)
        }
        var list = ["#EXTM3U"], sizes = 0
        for line in lines.dropFirst() {
            if line.hasPrefix("#EXT-X-STREAM-INF:") {
                if sizes == 0 { list += extra }
                sizes += 1
                list.append(line + more)
            } else if line.hasPrefix("#") {
                list.append(line.replacing(/URI="([^"]+)"/) { found in "URI=\"\(URL(string: String(found.1), relativeTo: film.stream)?.absoluteString ?? String(found.1))\"" })
            } else if let size = URL(string: line, relativeTo: film.stream) {
                list.append(size.absoluteString)
            }
        }
        return sizes > 0 ? list.joined(separator: "\n") + "\n" : nil
    }

    private static func quoted(_ text: String) -> String { text.replacing("\"", with: "'") }

    /// The feed writes "English / ES-MX" or "Spanish (MX) / EN". The first one is spoken. "Visual" films have no words.
    static func spoken(_ language: String) -> String? {
        ["English": "en", "Spanish (MX)": "es-MX", "Español": "es", "Français": "fr", "Russian": "ru", "Punjabi": "pa", "Greek": "el",
         "Mandarin": "zh", "Japanese": "ja", "Italiano": "it", "Português": "pt"][language.components(separatedBy: " / ")[0]]
    }

    private func page(_ path: String) async -> (type: String, text: String)? {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count == 2, let show = shows[parts[0]] else { return nil }
        let list = "application/vnd.apple.mpegurl"
        if parts[1] == "film.m3u8" { return (list, show.playlist) }
        let file = parts[1] as NSString
        guard let track = show.film.captions.first(where: { $0.code == file.deletingPathExtension }) else { return nil }
        switch file.pathExtension {
        case "m3u8":
            let length = show.film.seconds ?? 6 * 3600
            return (list, "#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:\(Int(length.rounded(.up)))\n#EXT-X-MEDIA-SEQUENCE:0\n#EXT-X-PLAYLIST-TYPE:VOD\n#EXTINF:\(length),\n\(track.code).vtt\n#EXT-X-ENDLIST\n")
        case "vtt":
            // An empty file if the captions can't be had: with a missing one, the film would never start.
            return ("text/vtt", CaptionFile.vtt(await Self.lines(of: track) ?? [], firstPicture: Self.firstPicture, plain: CaptionFile.viewerHasStyle))
        default: return nil
        }
    }

    // MARK: The server

    private func open() async -> NWEndpoint.Port? {
        if let listener, listener.state == .ready { return listener.port }
        if let opening { return await opening.value }
        let task = Task { () -> NWEndpoint.Port? in
            for _ in 0..<5 where port != .any {
                if let same = await listen(at: port) { return same }
                try? await Task.sleep(for: .milliseconds(100))      // the old one may not be quite gone
            }
            return await listen(at: .any)
        }
        opening = task
        let result = await task.value
        opening = nil
        if let result { port = result }
        return result
    }

    private func listen(at port: NWEndpoint.Port) async -> NWEndpoint.Port? {
        listener?.cancel()
        listener = nil
        let how = NWParameters.tcp
        how.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)      // nobody else on the network can reach it
        how.allowLocalEndpointReuse = true
        guard let new = try? NWListener(using: how) else { return nil }
        new.newConnectionHandler = { [weak self] connection in Task { await self?.answer(connection) } }
        let ready = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            new.stateUpdateHandler = { [weak new] state in
                switch state {
                case .ready: new?.stateUpdateHandler = nil; done.resume(returning: true)
                case .failed, .cancelled, .waiting: new?.stateUpdateHandler = nil; done.resume(returning: false)
                default: break
                }
            }
            new.start(queue: queue)
        }
        guard ready else { new.cancel(); return nil }
        listener = new
        return new.port
    }

    private func answer(_ connection: NWConnection) async {
        connection.start(queue: queue)
        defer { connection.cancel() }
        var request = Data()
        while request.range(of: Data("\r\n\r\n".utf8)) == nil {
            guard request.count < 16_384, let more = await connection.next() else { return }
            request += more
        }
        let words = String(decoding: request.prefix { $0 != 13 }, as: UTF8.self).split(separator: " ")      // GET /name/film.m3u8 HTTP/1.1
        let page = words.count == 3 && words[0] == "GET" ? await page(String(words[1])) : nil
        let body = Data((page?.text ?? "").utf8)
        let head = "HTTP/1.1 \(page == nil ? "404 Not Found" : "200 OK")\r\nContent-Type: \(page?.type ?? "text/plain"); charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        await connection.finish(with: Data(head.utf8) + body)
    }

    private static func text(at url: URL) async -> String? {
        guard !Offline.pretend, let (data, reply) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8)), (reply as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return String(decoding: data, as: UTF8.self).replacing("\u{FEFF}", with: "")
    }
}

private extension NWConnection {
    /// The next piece that arrives, or nothing when the other side is gone.
    func next() async -> Data? {
        await withCheckedContinuation { done in
            receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, _ in done.resume(returning: data) }
        }
    }

    func finish(with data: Data) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            send(content: data, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in done.resume() })
        }
    }
}
