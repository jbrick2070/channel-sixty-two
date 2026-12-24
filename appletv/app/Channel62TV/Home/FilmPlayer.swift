import AVKit
import MediaAccessibility
import SwiftUI

/// A film in Apple's own player, with our captions. The station logo lies on top, so it stays while the player shows its controls.
struct FilmPlayer: View {
    let film: Film
    var start = 0.0
    var ended: (() -> Void)?      // without this, the film stays on its last picture

    var body: some View {
        ApplePlayer(film: film, start: start, ended: ended).ignoresSafeArea().overlay { StationLogo() }
    }
}

private struct ApplePlayer: UIViewControllerRepresentable {
    let film: Film, start: Double, ended: (() -> Void)?

    func makeCoordinator() -> Projector { Projector(film: film, start: start, ended: ended) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        // The intro lets the viewer's own music play on. A film doesn't.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        let controller = AVPlayerViewController()
        controller.player = context.coordinator.player
        controller.view.accessibilityIdentifier = "player"
        context.coordinator.begin()
        return controller
    }
    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Projector) { coordinator.stop() }

    /// Puts the film on: with captions if it has any, and without them rather than not at all.
    @MainActor
    final class Projector {
        let player = AVPlayer()
        private let film: Film, start: Double, ended: (() -> Void)?, asked = CACurrentMediaTime()
        private var token: (any NSObjectProtocol)?, work: Task<Void, Never>?
        private var plain = CaptionFile.viewerHasStyle, helped = false

        init(film: Film, start: Double, ended: (() -> Void)?) { (self.film, self.start, self.ended) = (film, start, ended) }

        func begin() {
            work = Task {
                // The viewer can change the caption settings during a film, and while it's still loading.
                var changes = NotificationCenter.default.notifications(named: Notification.Name(kMACaptionAppearanceSettingsChangedNotification as String)).map { _ in }.makeAsyncIterator()
                let captioned = await CaptionServer.shared.playlist(for: film)
                guard !Task.isCancelled else { return }
                play(captioned ?? film.stream, from: start)
                guard let captioned else { return }
                guard await ready() else { return Task.isCancelled ? () : play(film.stream, from: start) }
                await help()
                while await changes.next(isolation: MainActor.shared) != nil {
                    if CaptionFile.viewerHasStyle == plain { await help(); continue }      // perhaps captions were turned on
                    // The captions come in the new style, so the film is loaded again.
                    // Not while it's paused: Apple's time bar would jump to the beginning, and the film would go on from there.
                    while player.timeControlStatus == .paused { guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return } }
                    guard CaptionFile.viewerHasStyle != plain else { continue }      // changed back in the meantime
                    plain.toggle()
                    let here = player.currentTime().seconds
                    play(captioned, from: here, live: false)
                    if await ready() { await help() } else if !Task.isCancelled { return play(film.stream, from: here, live: false) }
                }
            }
        }

        private func ready() async -> Bool {
            guard let item = player.currentItem else { return false }
            for _ in 0..<150 where item.status == .unknown {
                try? await Task.sleep(for: .milliseconds(200))
                if Task.isCancelled { return false }
            }
            return item.status == .readyToPlay
        }

        /// Someone who has captions always on, on an Apple TV in French, gets none from Apple's player if a film only has them in English and Spanish.
        /// Then these are better than nothing: first another language of theirs, then English, then whatever there is.
        private func help() async {
            let wanted = MACaptionAppearanceGetDisplayType(.user) == .alwaysOn
            guard wanted || helped, let item = player.currentItem, let group = try? await item.asset.loadMediaSelectionGroup(for: .legible), !Task.isCancelled else { return }
            if !wanted { helped = false; return item.selectMediaOptionAutomatically(in: group) }      // no longer always on: Apple's player decides again
            // The player also lists a "forced only" twin of every language, which is empty here.
            func full(_ option: AVMediaSelectionOption) -> Bool { !option.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }
            let picked = item.currentMediaSelection.selectedMediaOption(in: group)
            guard picked.map(full) != true else { return }
            helped = true
            let options = group.options.filter(full), theirs = (MACaptionAppearanceCopySelectedLanguages(.user).takeRetainedValue() as? [String] ?? []) + Locale.preferredLanguages
            let best = AVMediaSelectionGroup.mediaSelectionOptions(from: options, filteredAndSortedAccordingToPreferredLanguages: theirs).first
            item.select(best ?? options.first { $0.extendedLanguageTag?.hasPrefix("en") == true } ?? options.first, in: group)
        }

        func stop() {
            work?.cancel()
            token.map(NotificationCenter.default.removeObserver)
            player.pause()
        }

        /// `live`: from the dial, the film goes on where it is by now.
        private func play(_ address: URL, from second: Double, live: Bool = true) {
            let item = AVPlayerItem(url: address)
            item.externalMetadata = [(.commonIdentifierTitle, film.title), (.commonIdentifierDescription, film.about)].map { id, text in
                let entry = AVMutableMetadataItem()
                entry.identifier = id
                entry.value = text as NSString
                entry.extendedLanguageTag = "und"
                return entry
            }
            token.map(NotificationCenter.default.removeObserver)
            if let ended { token = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { _ in ended() } }
            if second > 0 {
                // Never into the last seconds: a film that opens at its very end stands still and doesn't say that it's over.
                let there = min(second + (live ? CACurrentMediaTime() - asked : 0), max(0, (film.seconds ?? .infinity) - 5))
                item.seek(to: CMTime(seconds: there, preferredTimescale: 600), completionHandler: nil)
            }
            helped = false
            player.replaceCurrentItem(with: item)
            player.play()
        }
    }
}
