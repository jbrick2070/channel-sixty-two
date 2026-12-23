// SPIKE ONLY. Runs on macOS AVFoundation (the HLS engine tvOS also uses); it does not prove tvOS behavior.
// Usage: probe <masterURL> <languageTag|none|auto> <seconds> [--loader]
import AVFoundation
import Foundation

final class Loader: NSObject, AVAssetResourceLoaderDelegate {
    // Option (b): the app supplies playlists itself through a custom URL scheme.
    func resourceLoader(_ l: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource r: AVAssetResourceLoadingRequest) -> Bool {
        guard let u = r.request.url, var c = URLComponents(url: u, resolvingAgainstBaseURL: false) else { return false }
        c.scheme = "http"
        print("LOADER asked for \(u.lastPathComponent)")
        URLSession.shared.dataTask(with: c.url!) { d, resp, e in
            guard let d, (resp as? HTTPURLResponse)?.statusCode == 200 else { r.finishLoading(with: e ?? URLError(.badServerResponse)); return }
            r.contentInformationRequest?.contentType = u.pathExtension == "vtt" ? "org.w3.webvtt" : "public.m3u-playlist"
            r.contentInformationRequest?.contentLength = Int64(d.count)
            r.dataRequest?.respond(with: d); r.finishLoading()
        }.resume()
        return true
    }
}
final class Cues: NSObject, AVPlayerItemLegibleOutputPushDelegate {
    func legibleOutput(_ o: AVPlayerItemLegibleOutput, didOutputAttributedStrings s: [NSAttributedString], nativeSampleBuffers: [Any], forItemTime t: CMTime) {
        let text = s.map(\.string).joined(separator: " / ").replacingOccurrences(of: "\n", with: " ")
        print(String(format: "CUE %.3f %@", t.seconds, text.isEmpty ? "(clear)" : String(text.prefix(50))))
    }
}
setvbuf(stdout, nil, _IOLBF, 0)
let a = CommandLine.arguments, useLoader = a.contains("--loader")
var url = URL(string: a[1])!
let loader = Loader(), cues = Cues()
if useLoader { var c = URLComponents(url: url, resolvingAgainstBaseURL: false)!; c.scheme = "ch62hls"; url = c.url! }
let asset = AVURLAsset(url: url)
if useLoader { asset.resourceLoader.setDelegate(loader, queue: DispatchQueue(label: "loader")) }
Task { @MainActor in
    do {
        for ch in [AVMediaCharacteristic.audible, .legible] {
            let g = try await asset.loadMediaSelectionGroup(for: ch)
            print("GROUP \(ch.rawValue):", g?.options.map { "\($0.extendedLanguageTag ?? "nil")=\($0.displayName)" } ?? [])
        }
        let item = AVPlayerItem(asset: asset)
        let out = AVPlayerItemLegibleOutput(); out.setDelegate(cues, queue: .main); item.add(out)
        let p = AVPlayer(playerItem: item); p.isMuted = true
        if a[2] != "auto", let g = try await asset.loadMediaSelectionGroup(for: .legible) {
            item.select(g.options.first { $0.extendedLanguageTag == a[2] }, in: g)
        }
        if let i = a.firstIndex(of: "--rate") { p.play(); try await Task.sleep(nanoseconds: 3_000_000_000); print("CANFF", item.canPlayFastForward); p.rate = Float(a[i + 1])! } else { p.play() }
        let end = Date().addingTimeInterval(Double(a[3])!)
        while Date() < end { try await Task.sleep(nanoseconds: 250_000_000); if item.status == .failed { break } }
        if let g = try await asset.loadMediaSelectionGroup(for: .legible) { print("SELECTED", item.currentMediaSelection.selectedMediaOption(in: g)?.extendedLanguageTag ?? "none") }
        print("STATUS \(item.status.rawValue) time \(item.currentTime().seconds) duration \(item.duration.seconds) error \(item.error?.localizedDescription ?? "none")")
        print("FASTFWD \(item.canPlayFastForward) variants \(asset.variants.count)")
        for e in item.errorLog()?.events ?? [] { print("ERRLOG \(e.errorStatusCode) \(e.errorComment ?? "") \(e.uri ?? "")") }
    } catch { print("FAILED \(error)") }
    exit(0)
}
RunLoop.main.run()
