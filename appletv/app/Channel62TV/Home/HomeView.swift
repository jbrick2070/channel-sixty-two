import AVKit
import SwiftUI

/// The first version of Home: every row of the real feed, with Apple's own focus effect and player.
/// It always opens on the station's own music video.
struct HomeView: View {
    let feed: Feed
    let showIntro: () -> Void
    @State private var playing: Film?
    @State private var scrolled = false
    @FocusState private var focused: String?
    @Environment(\.isEnabled) private var ready

    private var first: String? { feed.rows.first.flatMap { row in row.films.first.map { row.id + "/" + $0.id } } }
    private var film: Film? { feed.rows.flatMap(\.films).first { focused?.hasSuffix("/" + $0.id) == true } ?? feed.rows.first?.films.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(film?.title ?? "Channel 62½").font(.title2.bold()).lineLimit(3)
                    Text([film?.lengthLabel, film?.language, film?.category].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).font(.callout).foregroundStyle(Theme.orange)
                    Text(film?.summary ?? "").font(.callout).foregroundStyle(Theme.quiet).lineLimit(3)
                    Spacer(minLength: 0)
                    Button("Watch the intro", systemImage: "sparkles.tv", action: showIntro)
                }
                .shadow(color: .black.opacity(0.6), radius: 8)
                .frame(width: 800, height: 440, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()
                ForEach(feed.rows) { row in
                    VStack(alignment: .leading, spacing: 18) {
                        Text(row.title).font(.headline)
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: 40) {
                                ForEach(row.films) { film in
                                    Button { playing = film } label: {
                                        AsyncImage(url: film.poster) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.08) }
                                            .frame(width: 400, height: 225).clipped()
                                    }
                                    .buttonStyle(.card)
                                    .focused($focused, equals: row.id + "/" + film.id)
                                    .accessibilityLabel("\(film.title). \(film.lengthLabel). \(film.language).")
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
        .background(alignment: .topTrailing) {
            ZStack(alignment: .topTrailing) {
                Theme.background
                BigPicture(film: film).opacity(scrolled ? 0 : 1)
            }
            .ignoresSafeArea()
        }
        .defaultFocus($focused, first)
        .onChange(of: ready) { _, now in if now { focused = first } }      // the intro just ended
        .fullScreenCover(item: $playing) { film in FilmPlayer(film: film).ignoresSafeArea() }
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
                        AsyncImage(url: film.poster) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    }
                }
                .id(film.id)
                .transition(.opacity)
            }
        }
        .frame(width: 1280, height: 720).clipped()
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.42)], startPoint: .leading, endPoint: .trailing) }
        .mask { LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
        .animation(.easeOut(duration: 0.35), value: film?.id)
        .accessibilityHidden(true)
    }
}

/// Apple's own player.
private struct FilmPlayer: UIViewControllerRepresentable {
    let film: Film
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController(), item = AVPlayerItem(url: film.stream)
        item.externalMetadata = [(.commonIdentifierTitle, film.title), (.commonIdentifierDescription, film.summary)].map { id, text in
            let entry = AVMutableMetadataItem()
            entry.identifier = id
            entry.value = text as NSString
            entry.extendedLanguageTag = "und"
            return entry
        }
        controller.player = AVPlayer(playerItem: item)
        controller.player?.play()
        // The station logo sits above the picture and below the player's controls.
        let logo = UIHostingController(rootView: StationLogo())
        logo.view.backgroundColor = .clear
        logo.view.frame = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        controller.addChild(logo)
        controller.contentOverlayView?.addSubview(logo.view)
        logo.didMove(toParent: controller)
        controller.view.accessibilityIdentifier = "player"
        return controller
    }
    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: ()) { controller.player?.pause() }
}
