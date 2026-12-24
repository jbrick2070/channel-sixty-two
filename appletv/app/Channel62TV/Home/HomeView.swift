import AVKit
import SwiftUI

/// The first version of Home: every row of the real feed, with Apple's own focus effect and player.
/// It always opens on the station's own music video.
struct HomeView: View {
    let feed: Feed
    @Binding var browsing: Bool
    let showIntro: () -> Void
    @State private var playing: Film?
    @State private var dial: Dial?
    @State private var scrolled = false
    @FocusState private var focused: String?
    @Environment(\.isEnabled) private var ready
    @ScaledMetric(relativeTo: .callout) private var grown = 1.0      // the text size from the Apple TV's Settings, 1.0 to 1.7

    private var first: String? { feed.rows.first.flatMap { row in row.films.first.map { row.id + "/" + $0.id } } }
    /// Then the words get the whole width, and there is no picture behind them.
    private var large: Bool { grown > 1.3 }
    /// Fewer and bigger cards, with room for their titles.
    private var card: CGSize { let width = (400 * min(grown, 1.25)).rounded(); return CGSize(width: width, height: (width * 9 / 16).rounded()) }
    private var film: Film? { feed.rows.flatMap(\.films).first { focused?.hasSuffix("/" + $0.id) == true } ?? feed.rows.first?.films.first }

    var body: some View {
        ScrollViewReader(content: rows).background(alignment: .topTrailing) {
            ZStack(alignment: .topTrailing) {
                Theme.background
                if !large { BigPicture(film: film).opacity(scrolled ? 0 : 1) }
            }
            .ignoresSafeArea()
        }
    }

    private func rows(_ page: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                VStack(alignment: .leading, spacing: 14) {
                    // VoiceOver has all of this on the card. Here it would go on reading by itself after every film.
                    Group {
                        Text(film?.title ?? "Channel 62").font(.title2.bold()).lineLimit(large ? 2 : 3).layoutPriority(1)
                        Text(film?.facts.joined(separator: " · ") ?? "").font(.callout).foregroundStyle(Theme.orange).lineLimit(2)
                        Text(film?.about ?? "").font(.callout).foregroundStyle(Theme.quiet).lineLimit(large ? 3 : 4)
                    }
                    .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    HStack(spacing: 36) {
                        Button("Watch the intro", systemImage: "sparkles.tv", action: showIntro)
                        if Dial.stations(in: feed).count > 1 {
                            Button("Turn the dial", systemImage: "antenna.radiowaves.left.and.right") { dial = Dial(feed: feed) }
                        }
                    }
                }
                .shadow(color: .black.opacity(0.6), radius: 8)
                .frame(width: large ? 1660 : 900, height: large ? 332 + 140 * grown : 480 + 150 * (grown - 1), alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()
                .id("top")
                ForEach(feed.rows) { row in
                    VStack(alignment: .leading, spacing: 18) {
                        Text(Words.of(row.title)).font(.headline).accessibilityAddTraits(.isHeader)
                        ScrollView(.horizontal) {
                            LazyHStack(alignment: .top, spacing: 40) {
                                ForEach(row.films) { film in
                                    let id = row.id + "/" + film.id
                                    VStack(alignment: .leading, spacing: 24) {
                                        Button { playing = film } label: {
                                            Poster(url: film.poster, width: card.width) { Color.white.opacity(0.08) }
                                                .frame(width: card.width, height: card.height).clipped()
                                        }
                                        .buttonStyle(.card)
                                        .focused($focused, equals: id)
                                        .accessibilityLabel(film.spoken)
                                        .accessibilityHint(film.spokenHint)
                                        .accessibilityCustomContent(Text(film.about), Text(film.facts.joined(separator: ", ")))
                                        // The first row has the titles above it. Without a second copy, all of it fits on the screen in large text too.
                                        if !large || row.id != feed.rows.first?.id {
                                            Text(film.title).font(.caption).foregroundStyle(focused == id ? Theme.text : Theme.quiet)
                                                .lineLimit(large ? 3 : 2, reservesSpace: true)
                                                .frame(width: card.width, alignment: .topLeading)
                                                .accessibilityHidden(true)      // the card says it
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 24)
                        }
                        .scrollClipDisabled()
                    }
                }
            }
        }
        .scrollClipDisabled()
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 120 } action: { _, now in withAnimation(.easeOut(duration: 0.3)) { scrolled = now } }
        .defaultFocus($focused, first)
        .onChange(of: playing != nil || dial != nil) { _, open in if open { IntroDirector.onAir?.stop() } }      // no last notes over a film
        .onChange(of: playing != nil || dial != nil || scrolled) { _, now in browsing = now }
        .onChange(of: focused) { _, now in
            // tvOS likes room below the selected card. In large text that would push the title off the top.
            if large, let now, let row = feed.rows.first, now.hasPrefix(row.id + "/") { withAnimation(.easeOut(duration: 0.3)) { page.scrollTo("top", anchor: .top) } }
        }
        .onChange(of: ready) { _, now in if now { focused = first } }      // the intro just ended
        .onChange(of: feed) {
            // The selected film left its row with the new list.
            if let was = focused, !feed.rows.contains(where: { row in row.films.contains { row.id + "/" + $0.id == was } }) { focused = first }
        }
        .fullScreenCover(item: $playing) { film in FilmPlayer(film: film).ignoresSafeArea() }
        .fullScreenCover(isPresented: Binding { dial != nil } set: { if !$0 { dial = nil } }) {
            if let dial { DialView(feed: feed, dial: dial) { self.dial = nil } }
        }
        .onAppear {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "dialNow"), dial == nil { dial = Dial(feed: feed) }      // test builds can open on the dial
            if let id = UserDefaults.standard.string(forKey: "filmNow"), playing == nil { playing = feed.rows.flatMap(\.films).first { $0.id == id } }      // or on a film
            #endif
        }
    }
}

/// A film's picture, no bigger in memory than on screen. At full size each one takes 8 MB, and Home has dozens.
private struct Poster<Waiting: View>: View {
    let url: URL?
    let width: Double
    @ViewBuilder let waiting: Waiting
    @State private var picture: UIImage?
    @State private var shown: URL?
    @Environment(\.displayScale) private var scale

    var body: some View {
        ZStack { if let picture { Image(uiImage: picture).resizable().scaledToFill() } else { waiting } }
            .task(id: url) {
                guard let url, url != shown else { return }
                while !Task.isCancelled {
                    if let new = await Self.load(url, pixels: width * scale) { (picture, shown) = (new, url); return }
                    try? await Task.sleep(for: .seconds(20))      // no internet: it may come back
                }
            }
    }

    private static func load(_ url: URL, pixels: Double) async -> UIImage? {
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return await Task.detached {
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: pixels] as CFDictionary
            return CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options) }.map { UIImage(cgImage: $0) }
        }.value
    }
}

/// The selected film, large behind the titles.
private struct BigPicture: View {
    let film: Film?
    var body: some View {
        ZStack {
            if let film {
                Group {
                    if film.id == Feed.ourSong, let ours = UIImage(named: "welikeyou.jpg") {
                        Image(uiImage: ours).resizable().scaledToFill()
                    } else {
                        Poster(url: film.poster, width: 1280) { Color.clear }
                    }
                }
                .id(film.id)
                .transition(.opacity)
            }
        }
        .frame(width: 1280, height: 720).clipped()
        // The titles end at 0.27. Even over a white picture they have a contrast of 4.5 to 1.
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.07), location: 0.27), .init(color: .black, location: 0.6)], startPoint: .leading, endPoint: .trailing) }
        .mask { LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
        .animation(.easeOut(duration: 0.35), value: film?.id)
        .accessibilityHidden(true)
        .accessibilityIdentifier("big picture")
    }
}
