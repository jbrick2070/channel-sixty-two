import AVFoundation
import SwiftUI

/// A film that is ready before it's needed, so it starts exactly when asked.
@MainActor
final class Reel {
    let player: AVPlayer
    let url: URL
    private(set) var ready = false
    private let ear = CaptionEar()
    private var captionGroup: AVMediaSelectionGroup?
    private var captionChoices: [String: AVMediaSelectionOption] = [:]

    init(url: URL) {
        self.url = url
        player = AVPlayer(url: url)
        player.isMuted = true
        player.automaticallyWaitsToMinimizeStalling = false
        player.preventsDisplaySleepDuringVideoPlayback = false
    }

    convenience init?(clip: String) {
        guard let url = Bundle.main.url(forResource: clip, withExtension: "mp4") else { return nil }
        self.init(url: url)
    }

    /// Loads the film and waits on the exact frame.
    func cue(at seconds: Double, timeout: Double = 10) async {
        let limit = CACurrentMediaTime() + timeout
        while player.currentItem?.status != .readyToPlay || player.status != .readyToPlay {
            if Task.isCancelled || CACurrentMediaTime() > limit || player.currentItem?.status == .failed { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
        await seek(seconds)
        guard !Task.isCancelled else { return }
        ready = await player.preroll(atRate: 1)
    }

    func seek(_ seconds: Double) async {
        await player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func roll() { player.setRate(1, time: .invalid, atHostTime: CMClockGetTime(CMClockGetHostTimeClock())) }
    func pause() { player.pause() }
    /// Stops loading. The film is gone afterwards.
    func close() { player.pause(); player.replaceCurrentItem(with: nil) }
    var seconds: Double { player.currentTime().seconds }

    // MARK: Captions

    func loadCaptions() async {
        guard let item = player.currentItem, let group = try? await item.asset.loadMediaSelectionGroup(for: .legible) else { return }
        captionGroup = group
        // The player also lists a "forced only" twin of every language, which is empty here.
        for option in group.options where !option.hasMediaCharacteristic(.containsOnlyForcedSubtitles) {
            if let code = option.locale?.language.languageCode?.identifier(.alpha2) ?? option.extendedLanguageTag { captionChoices[code] = option }
        }
        let output = AVPlayerItemLegibleOutput()
        output.setDelegate(ear, queue: .main)
        item.add(output)
    }

    var captionLanguages: [String] { Array(captionChoices.keys) }

    // intro:begin captions
    /// Switches the captions while the film keeps playing. Reports back when the new words are on screen.
    func showCaptions(_ language: String, shown: @escaping @MainActor (String, Double) -> Void) {
        guard let item = player.currentItem, let group = captionGroup, let option = captionChoices[language] else { return }
        let asked = CACurrentMediaTime()
        ear.heard = { words in shown(words, (CACurrentMediaTime() - asked) * 1000) }
        item.select(option, in: group)
    }
    // intro:end

    func colorCaptions(yellow: Bool) {
        let color = [kCMTextMarkupAttribute_ForegroundColorARGB as String: [1, 0.92, 0.88, 0.12]]
        // Always a list, never nil: AVFoundation crashes when the rules are set to nil (tvOS 27.3 simulator).
        player.currentItem?.textStyleRules = yellow ? [AVTextStyleRule(textMarkupAttributes: color)].compactMap { $0 } : []
    }

    func listen(_ heard: @escaping @MainActor (String) -> Void) { ear.heard = heard }

    private final class CaptionEar: NSObject, AVPlayerItemLegibleOutputPushDelegate, @unchecked Sendable {   // only used on the main queue
        var heard: (@MainActor (String) -> Void)?
        func legibleOutput(_ output: AVPlayerItemLegibleOutput, didOutputAttributedStrings strings: [NSAttributedString], nativeSampleBuffers: [Any], forItemTime itemTime: CMTime) {
            let words = strings.map(\.string).joined(separator: "\n")
            guard !words.isEmpty else { return }
            MainActor.assumeIsolated { heard?(words) }
        }
    }
}

/// The picture of a film.
struct Screen: UIViewRepresentable {
    let player: AVPlayer?
    var fill = false

    func makeUIView(context: Context) -> Surface { Surface() }
    func updateUIView(_ view: Surface, context: Context) {
        if view.film.player !== player { view.film.player = player }
        view.film.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var film: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
