import SwiftUI

/// The whole show: rain behind, the demo in front, the two voices below.
struct IntroView: View {
    let feed: Feed
    @Binding var logo: StationLogo.Place
    let onEnd: () -> Void
    @State private var director: IntroDirector?
    @State private var leaving = false
    @State private var skipped = false

    /// Two thirds of the screen belong to the demo.
    static let stage = CGRect(x: 176, y: 20, width: 1568, height: 882)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            if let director { show(director).dynamicTypeSize(.large) }      // a timed show, like a film: its text has one size
            if let director, director.demo.id != "finale" { SkipHint() }
            AnyPress { finish() }.frame(width: 1, height: 1)
        }
        .frame(width: 1920, height: 1080)
        .ignoresSafeArea()
        .opacity(leaving || director?.happened.contains("home") == true ? 0 : 1)
        .animation(.easeOut(duration: leaving ? 0.08 : 0.7), value: leaving || director?.happened.contains("home") == true)
        .task {
            guard director == nil, !leaving, let made = IntroDirector(feed: feed) else { return onEnd() }
            director = made
            await made.start()
        }
        .onChange(of: director?.happened) { _, happened in
            guard director?.demo.id == "finale", let happened, !leaving else { return }
            // The giant 62½ on the card becomes the small one in the corner, and stays.
            if happened.contains("home") {
                handOver(director)
                withAnimation(director?.calm == true ? .easeOut(duration: 0.3) : .spring(duration: 0.75, bounce: 0.15)) { logo = .corner }
            } else if happened.contains("ack") {
                logo = .card
            } else if happened.contains("slam") {
                logo = .cardHidden
            }
        }
        .onChange(of: director?.ended) { _, ended in if ended == true, !leaving || skipped { onEnd() } }
    }

    @ViewBuilder private func show(_ director: IntroDirector) -> some View {
        CodeRain(director: director)
        if !director.wide || director.demo.id == "handshake" {
            // Quieter code behind the chat.
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.72), location: 0.35), .init(color: .black.opacity(0.82), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(width: 1920, height: 260).offset(y: 820)
        }
        if director.demo.id == "finale" { FinaleView(director: director) }
        stage(director)
        Voices(director: director)
        LyricsView(director: director)
    }

    /// Home works as soon as it can be seen. The last notes of the song play on.
    private func handOver(_ director: IntroDirector?) {
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !leaving else { return }
            leaving = true
            onEnd()
            while let director, !director.ended { try? await Task.sleep(for: .milliseconds(100)) }
        }
    }

    private func finish() {
        guard !leaving else { return }
        leaving = true
        skipped = true
        director?.stop()
    }

    @ViewBuilder private func stage(_ director: IntroDirector) -> some View {
        let demo = director.demo
        if demo.id == "handshake" {
            HandshakeView(director: director)
        } else if demo.id != "finale" {
            ZStack(alignment: .topLeading) {
                Theme.background
                DemoStage(director: director)
                if !demo.title.isEmpty {
                    Text(demo.title).font(.system(size: 29, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 20).padding(.vertical, 9)
                        .background(.black.opacity(0.62), in: .capsule).padding(24)
                }
            }
            .frame(width: Self.stage.width, height: Self.stage.height)
            .clipShape(.rect(cornerRadius: 22))
            .shadow(color: .black, radius: 30)
            .scaleEffect(0.925, anchor: .top)      // leaves a row for the song's words
            .offset(x: Self.stage.minX, y: 14)
            .id(demo.id)
            .transition(.opacity.animation(.easeOut(duration: 0.12)))
        }
    }
}

private struct DemoStage: View {
    let director: IntroDirector
    var body: some View {
        Group {
            switch director.demo.id {
            case "captions": CaptionsView(demo: director.captions)
            case "clock": ClockView(demo: director.clockDemo, director: director)
            case "channels": ChannelsView(demo: director.channelsDemo)
            case "search": SearchView(demo: director.search)
            case "resume": ResumeView(demo: director.resume, director: director)
            case "speed": SpeedView(demo: director.speed, director: director)
            case "together": TogetherView(demo: director.together)
            case "onair": OnAirView(demo: director.onAir)
            case "ask": AskView(demo: director.ask)
            case "list": ListView(demo: director.list)
            case "read": ReadView(demo: director.read)
            default: EmptyView()
            }
        }
        .frame(width: IntroView.stage.width, height: IntroView.stage.height)
    }
}

/// The code at work, the measurement, and the two characters.
private struct Voices: View {
    let director: IntroDirector

    private var halfSize: (pixel: CGFloat, size: CGFloat) {
        switch director.demo.id {
        case "speed" where director.happened.contains("pip"): (2, 16)
        case "read": director.happened.contains("toobig") ? (8, 15) : director.happened.contains("bigger") ? (6, 15) : (4, 15)
        case "captions": (4, 18)
        default: (3, 15)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if director.demo.id != "finale" || !director.happened.contains("slam") {
                HStack(spacing: 24) {
                    HStack(spacing: 14) {
                        if !director.codeLine.isEmpty { RoundedRectangle(cornerRadius: 2).fill(Theme.green).frame(width: 5, height: 28) }
                        Text(director.codeLine).foregroundStyle(Theme.code)
                    }
                    Spacer(minLength: 24)
                    Text(director.reading).foregroundStyle(Theme.cyan)
                }
                .font(.system(size: 25, weight: .semibold, design: .monospaced))
                .lineLimit(1).minimumScaleFactor(0.88)
                .shadow(color: .black, radius: 3).shadow(color: .black, radius: 6)
                .frame(width: 1568, height: 34).offset(x: 176, y: 912)
            }
            if director.demo.id != "finale" {
                HStack(alignment: .center, spacing: 40) {
                Text((director.sixtyTwo?.text ?? "") + (director.sixtyTwo?.text == "SYN" ? "▮" : ""))
                    .font(.system(size: 42, weight: .bold, design: .monospaced)).foregroundStyle(Theme.green)
                    .shadow(color: .black, radius: 2).shadow(color: .black, radius: 8).shadow(color: Theme.green.opacity(0.5), radius: 12)
                    .lineLimit(2).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modifier(Speaking(id: director.sixtyTwo?.id ?? 0, other: director.half?.id ?? 0, calm: director.calm))
                    .id(director.sixtyTwo?.id)
                TimelineView(.animation) { _ in
                    PixelText(text: director.half?.text ?? "", pixel: halfSize.pixel, size: halfSize.size, maxWidth: 1240, time: director.time)
                }
                .fixedSize()
                .modifier(Speaking(id: director.half?.id ?? 0, other: director.sixtyTwo?.id ?? 0, calm: director.calm))
                .id(director.half?.id)
                }
                .frame(width: 1760, height: 88).offset(x: 80, y: 948)
            }
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
    }
}

/// Under the chat. Large text doesn't fit there, so then it's at the top.
private struct SkipHint: View {
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Text("Press any button to skip").grows(23, .medium).foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 2)
            .background(.black.opacity(0.62), in: .capsule)
            .padding(type.isAccessibilitySize ? 24 : 9)
            .frame(width: 1920, height: 1080, alignment: type.isAccessibilitySize ? .top : .bottom)
    }
}

/// A new line pops up; an older one steps back while the other character talks.
private struct Speaking: ViewModifier {
    let id: Int
    let other: Int
    let calm: Bool
    @State private var arrived = false
    func body(content: Content) -> some View {
        content
            .opacity(other > id + 1 ? 0.6 : 1)
            .offset(y: arrived || calm ? 0 : 10)
            .onAppear { withAnimation(.spring(duration: 0.2, bounce: 0.4)) { arrived = true } }
    }
}

/// Every press on the remote ends the intro. A swipe doesn't.
private struct AnyPress: UIViewRepresentable {
    let action: () -> Void
    func makeUIView(context: Context) -> Catcher {
        let view = Catcher()
        view.action = action
        view.isAccessibilityElement = true
        view.accessibilityLabel = String(localized: "The intro is playing. Press any button to skip it.")
        return view
    }
    func updateUIView(_ view: Catcher, context: Context) { view.action = action }

    final class Catcher: UIView {
        var action: () -> Void = {}
        override var canBecomeFocused: Bool { true }
        /// Listens on the whole window, so it works whatever has the focus.
        private lazy var ear: UILongPressGestureRecognizer = {
            let ear = UILongPressGestureRecognizer(target: self, action: #selector(pressed))
            ear.minimumPressDuration = 0
            ear.allowedPressTypes = [UIPress.PressType.select, .playPause, .upArrow, .downArrow, .leftArrow, .rightArrow].map { NSNumber(value: $0.rawValue) }
            ear.allowedTouchTypes = []
            return ear
        }()
        /// Back counts when it's let go. If this went away while it's still down, tvOS would leave the app.
        private lazy var back: UITapGestureRecognizer = {
            let back = UITapGestureRecognizer(target: self, action: #selector(left))
            back.allowedPressTypes = [NSNumber(value: UIPress.PressType.menu.rawValue)]
            return back
        }()
        override func willMove(toWindow new: UIWindow?) {
            super.willMove(toWindow: new)
            for one in [ear, back] { one.view?.removeGestureRecognizer(one); new?.addGestureRecognizer(one) }
        }
        // VoiceOver keeps the button presses for itself and calls these.
        override func accessibilityActivate() -> Bool { action(); return true }
        override func accessibilityPerformEscape() -> Bool { action(); return true }
        @objc private func left() { action() }
        @objc private func pressed() { if ear.state == .began { action() } }
    }
}

enum Theme {
    static let background = LinearGradient(colors: [Color(red: 0.094, green: 0.086, blue: 0.157), Color(red: 0.114, green: 0.086, blue: 0.204)], startPoint: .top, endPoint: .bottom)
    static let text = Color(red: 0.92, green: 0.92, blue: 0.92)
    static let quiet = Color(red: 0.83, green: 0.8, blue: 0.894)
    static let yellow = Color(red: 0.92, green: 0.88, blue: 0.118)
    static let orange = Color(red: 0.92, green: 0.47, blue: 0.125)
    static let cyan = Color(red: 0.14, green: 0.83, blue: 0.9)
    static let onAir = Color(red: 0.855, green: 0.188, blue: 0.188)
    static let green = Color(red: 0.35, green: 1, blue: 0.5)
    static let code = Color(red: 0.72, green: 1, blue: 0.8)
    /// Behind captions. Mostly solid, because many films have subtitles in the picture, right where the captions go.
    static let captionBox = Color(red: 0.14, green: 0.03, blue: 0.27).opacity(0.8)
}
