import MediaAccessibility
import MetalKit
import SwiftUI

/// The whole screen is the station. Slide to tune, click to stay with a film.
struct DialView: View {
    let feed: Feed
    let leave: () -> Void
    @State private var dial: Dial
    @State private var captions: DialCaptions?
    @State private var playing: Moment?
    @AppStorage("dialCaptions") private var showCaptions = true
    @State private var panel = 0.0      // how high the words and the scale stand
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var calm

    init(feed: Feed, dial: Dial, leave: @escaping () -> Void) {
        self.feed = feed
        self.leave = leave
        _dial = State(initialValue: dial)
    }

    var body: some View {
        ZStack {
            Color.black
            Bleed(dial: dial, running: playing == nil && phase == .active)
            Glass(dial: dial, captionsOn: showCaptions, height: $panel).opacity(dial.awake ? 1 : 0).animation(.easeOut(duration: 0.5), value: dial.awake)
            if showCaptions, let captions { CaptionLines(dial: dial, captions: captions, calm: calm, panel: panel) }
            StationLogo()
            Thumb(dial: dial, click: click, captions: switchCaptions, leave: leave)
        }
        .frame(width: 1920, height: 1080)
        .ignoresSafeArea()
        .onAppear {
            dial.start(calm: calm)
            if captions == nil { captions = DialCaptions(feed: feed) }      // once: it reads 19,000 lines
        }
        .onDisappear { dial.stopReceiving() }
        .onChange(of: calm) { _, now in dial.still(now) }
        .onChange(of: phase) { _, now in receive(playing == nil && now != .background) }      // Control Center doesn't stop the films
        .onChange(of: playing) { _, now in receive(now == nil && phase != .background) }
        .fullScreenCover(item: $playing) { FilmPlayer(film: $0.film, start: $0.position) { playing = nil }.ignoresSafeArea() }
    }

    private func switchCaptions() {
        showCaptions.toggle()
        dial.wake()
        AccessibilityNotification.Announcement(showCaptions ? String(localized: "Captions on") : String(localized: "Captions off")).post()
    }

    private func receive(_ on: Bool) { if on { dial.start(calm: calm) } else { dial.stopReceiving() } }

    /// On a station: this film from this second, in Apple's own player. On a half: the other film comes to the front.
    private func click() {
        switch dial.chosen {
        case .station(let i): if let on = dial.onNow(i) { playing = Moment(film: on.film, position: on.position) }
        case .half:
            dial.swap()
            if let film = dial.inFront { AccessibilityNotification.Announcement(String(localized: "In front: \(film.title)")).post() }
        }
    }
}

struct Moment: Identifiable, Equatable { let film: Film; let position: Double; var id: String { film.id } }

// MARK: The dial

/// A strip of lit glass with every station on it. It goes away when nobody turns the dial.
private struct Glass: View {
    let dial: Dial
    let captionsOn: Bool
    @Binding var height: Double
    static let fade = 170.0      // above the words
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .largeTitle) private var numberWidth = 480.0
    @ScaledMetric(relativeTo: .body) private var grown = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            HStack(alignment: .center, spacing: 56) {
                TimelineView(.animation(paused: !dial.awake)) { _ in
                    HStack(alignment: .lastTextBaseline, spacing: 14) {
                        Text(Words.megahertz(dial.mhz)).grows(124, .bold, .rounded, like: .largeTitle).monospacedDigit().fixedSize().foregroundStyle(Theme.yellow)
                        Text(verbatim: "MHz").grows(34, .semibold, like: .largeTitle).fixedSize().foregroundStyle(Theme.orange)
                    }
                }
                .frame(width: numberWidth, alignment: .leading)
                words.frame(maxWidth: .infinity, alignment: .leading)
            }
            Scale(dial: dial, grown: grown).frame(height: 48 + 44 * grown)
            // Side by side, or below each other where the words are too long for that.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 44) { hints }
                VStack(alignment: .leading, spacing: 12) { hints }
            }
            .grows(26, .medium).foregroundStyle(contrast == .increased ? .white : Theme.quiet)
        }
        .padding(.horizontal, 120).padding(.bottom, 60).padding(.top, Self.fade)
        .frame(width: 1920)
        .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
        // Dark enough where the words begin that they can be read over a white picture.
        .background(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(contrast == .increased ? 0.96 : 0.84), location: 0.26), .init(color: .black.opacity(contrast == .increased ? 1 : 0.9), location: 1)], startPoint: .top, endPoint: .bottom))
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var hints: some View {
        Label("Slide or press to tune", systemImage: "arrow.left.and.right").fixedSize()
        if case .half = dial.stop { Label("Click to swap", systemImage: "circle.lefthalf.filled").fixedSize() } else { Label("Click to watch this film", systemImage: "play.fill").fixedSize() }
        Label(captionsOn ? "Down: captions off" : "Down: captions on", systemImage: "captions.bubble").fixedSize()
    }

    private var words: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 8) {
                switch dial.stop {
                case .station(let i):
                    let on = dial.onNow(i)
                    line(Words.of(dial.stations[i].channel.title), on?.film.title ?? "", dial.silent ? String(localized: "No signal. Still listening.") : dial.onAir(i))
                case .half(let i):
                    Text(dial.silent ? "No signal. Still listening." : "The half: two films, one picture, only right now").grows(31, .semibold).foregroundStyle(Theme.orange).lineLimit(rows).minimumScaleFactor(0.8)
                    ForEach([i, i + 1], id: \.self) { n in
                        Text(dial.onNow(n)?.film.title ?? "").grows(38, .bold).foregroundStyle(Theme.text).lineLimit(rows).minimumScaleFactor(0.6)
                    }
                }
            }
        }
    }

    private var rows: Int { type.isAccessibilitySize ? 2 : 1 }

    private func line(_ over: String, _ title: String, _ under: String) -> some View {
        Group {
            Text(over).grows(31, .semibold).foregroundStyle(Theme.orange).lineLimit(rows)
            Text(title).grows(44, .bold).foregroundStyle(Theme.text).lineLimit(rows).minimumScaleFactor(0.6)
            Text(under).grows(29, .medium).foregroundStyle(contrast == .increased ? .white : Theme.quiet).monospacedDigit().lineLimit(rows)
        }
    }
}

/// The scale and its needle.
private struct Scale: View {
    let dial: Dial
    let grown: Double      // the numbers grow with the text size
    var body: some View {
        TimelineView(.animation(paused: !dial.awake)) { _ in
            let now = dial.mhz      // read here, so the canvas is drawn again when it changes
            Canvas { context, size in
                let first = dial.stations[0].mhz, range = dial.stations.last!.mhz - first, edge = 40 * grown
                func x(_ mhz: Double) -> Double { edge + (mhz - first) / range * (size.width - edge * 2) }
                for (i, station) in dial.stations.enumerated() {
                    let near = max(0, 1 - abs(station.mhz - now) / Dial.step), at = x(station.mhz)
                    context.fill(Path(CGRect(x: at - 2, y: 0, width: 4, height: 34)), with: .color(Theme.yellow.opacity(0.55 + near * 0.45)))
                    context.draw(Text(station.mhz == 62.5 ? "62½" : Words.megahertz(station.mhz, digits: 1)).font(.system(size: 28 * grown, weight: station.mhz == 62.5 ? .black : .semibold)).foregroundStyle(near > 0.5 || station.mhz == 62.5 ? Theme.yellow : Theme.quiet), at: CGPoint(x: at, y: 40 + 22 * grown))
                    guard i + 1 < dial.stations.count else { continue }
                    for n in 1..<10 {
                        let tick = x(station.mhz + Double(n) * Dial.step / 10)
                        context.fill(Path(CGRect(x: tick - 1, y: 0, width: 2, height: n == 5 ? 22 : 12)), with: .color(.white.opacity(n == 5 ? 0.7 : 0.35)))
                    }
                }
                let needle = Path(CGRect(x: x(now) - 3, y: -10, width: 6, height: 62))
                context.addFilter(.shadow(color: Theme.orange, radius: 14))
                context.fill(needle, with: .color(Theme.orange))
            }
        }
    }
}

// MARK: Captions

/// The lines being spoken on each station, in the viewer's language where the film has it.
@MainActor
final class DialCaptions {
    private let names: [URL: Set<String>]       // the same film can be in several rows, under several names
    // Two kinds of written Chinese: "zht" is the traditional one.
    private let mine = Locale.preferredLanguages.flatMap { $0.hasPrefix("zh-Hant") ? ["zht", "zh"] : [String($0.prefix(2))] } + ["en"]
    private var index: CaptionIndex?
    private var known: [URL: [(start: Double, text: String)]] = [:]
    private var asked: [URL: Date] = [:]

    init(feed: Feed) {
        names = feed.rows.flatMap(\.films).reduce(into: [:]) { $0[$1.stream, default: []].insert($1.id) }
        Task { index = await Task.detached { CaptionIndex() }.value }
    }

    func line(of film: Film?, at seconds: Double) -> String {
        guard let film else { return "" }
        if asked[film.stream, default: .distantPast].timeIntervalSinceNow < -30 { ask(film) }
        let lines = known[film.stream] ?? {
            guard let index else { return [] }
            let found = index.lines(of: names[film.stream] ?? [film.id], languages: mine)
            known[film.stream] = found
            return found
        }()
        guard let line = lines.last(where: { $0.start <= seconds }), seconds - line.start < 6 else { return "" }
        return line.text
    }

    /// The app has every line from the day it was made. The web has the new films, and what was translated or corrected since.
    private func ask(_ film: Film) {
        asked[film.stream] = .distantFuture
        guard let track = mine.lazy.compactMap({ code in film.captions.first { $0.code == code } }).first ?? film.captions.first else { return }
        Task {
            if let lines = await CaptionServer.lines(of: track), !lines.isEmpty {
                known[film.stream] = lines.map { ($0.start, $0.text) }.sorted { $0.0 < $1.0 }
            } else {
                asked[film.stream] = .now      // again in half a minute
            }
        }
    }
}

/// On a station, one caption in the middle. On a half, both films speak, side by side.
private struct CaptionLines: View {
    let dial: Dial
    let captions: DialCaptions
    let calm: Bool
    let panel: Double
    @State private var look = CaptionLook.now
    @ScaledMetric(relativeTo: .body) private var grown = 1.0
    /// Large text in the Settings makes these larger too, unless the caption style already does. A style with small captions stays small.
    private var bigger: Double { grown > 1 ? max(1, 44 * grown / look.size) : 1 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !dial.running)) { tick in
            let air = dial.air, beat = Int(tick.date.timeIntervalSinceReferenceDate * 12)
            ZStack(alignment: .bottom) {
                caption(dial.left, strength: air.a, other: air.b, side: -1, beat)
                caption(dial.left + 1, strength: air.b, other: air.a, side: 1, beat)
            }
            // Always on the words' upper edge, or low in the picture without them. Long lines grow upwards, and get smaller before they reach the logo.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.top, 130).padding(.bottom, dial.awake ? max(76, panel - Glass.fade + 24) : 76)
        }
        .animation(.easeOut(duration: 0.4), value: dial.awake)
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name(kMACaptionAppearanceSettingsChangedNotification as String)).receive(on: RunLoop.main)) { _ in look = .now }
    }

    @ViewBuilder private func caption(_ i: Int, strength: Float, other: Float, side: Double, _ beat: Int) -> some View {
        let receiver = dial.receivers[i], text = strength > 0.05 ? captions.line(of: receiver?.film, at: receiver?.seconds ?? 0) : ""
        if !text.isEmpty {
            let shared = Double(min(1, other * 2))
            // The line breaks in the files fit the whole width and the usual size. Two people speaking stay on two lines.
            let words = (shared > 0 || look.size * bigger > 60) && !text.contains("\n-") ? text.replacing("\n", with: " ") : text
            Text(calm ? words : Self.torn(words, by: Double(dial.air.snow), beat))
                .font(CaptionLook(words: look.words, box: look.box, size: look.size * bigger, own: look.own).font).foregroundStyle(look.words).multilineTextAlignment(.center)
                .lineLimit(look.size * bigger > 60 ? 5 : 3).minimumScaleFactor(0.5)
                .shadow(color: .black.opacity(look.bare ? 1 : 0), radius: look.bare ? 4 : 0)
                .padding(.horizontal, 22).padding(.vertical, 10)
                .background(look.box, in: .rect(cornerRadius: 12))
                .frame(width: 1400 - 580 * shared)
                .offset(x: side * 440 * shared)
                .opacity(Double(min(1, strength * 2)) * (1 - Double(dial.air.snow) * 0.6))
        }
    }

    /// Letters get lost in the snow, and come back with the signal.
    static func torn(_ text: String, by snow: Double, _ beat: Int) -> String {
        guard snow > 0.05 else { return text }
        let bits = Array("▚▞░▒/|=+*:.-")
        return String(text.enumerated().map { i, letter in letter == " " || CodeRain.random(i * 31 + beat * 7) > snow ? letter : bits[Int(CodeRain.random(i * 17 + beat) * Double(bits.count)) % bits.count] })
    }
}

// MARK: Picture

/// Both films, mixed by Bleed.metal.
private struct Bleed: UIViewRepresentable {
    let dial: Dial
    let running: Bool

    func makeCoordinator() -> Painter { Painter(dial: dial) }
    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.autoResizeDrawable = false
        view.drawableSize = CGSize(width: 1920, height: 1080)
        view.preferredFramesPerSecond = 60
        view.isUserInteractionEnabled = false
        context.coordinator.prepare(view)
        view.delegate = context.coordinator
        return view
    }
    func updateUIView(_ view: MTKView, context: Context) {
        view.isPaused = !running
        if !running { context.coordinator.forget() }
    }
    static func dismantleUIView(_ view: MTKView, coordinator: Painter) { view.isPaused = true; view.delegate = nil }

    @MainActor
    final class Painter: NSObject, MTKViewDelegate {
        private let dial: Dial
        private var queue: MTLCommandQueue?, pipeline: MTLRenderPipelineState?, cache: CVMetalTextureCache?, nothing: MTLTexture?
        private var pictures: [ObjectIdentifier: CVMetalTexture] = [:]
        private var dimmers: [ObjectIdentifier: Dimmer] = [:]

        init(dial: Dial) { self.dial = dial }

        func prepare(_ view: MTKView) {
            guard let device = view.device, let library = device.makeDefaultLibrary() else { return }
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: "wholeScreen")
            plan.fragmentFunction = library.makeFunction(name: "bleed")
            plan.colorAttachments[0].pixelFormat = view.colorPixelFormat
            pipeline = try? device.makeRenderPipelineState(descriptor: plan)
            queue = device.makeCommandQueue()
            CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
            nothing = device.makeTexture(descriptor: .texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false))
            nothing?.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [0, 0, 0, 255] as [UInt8], bytesPerRow: 4)
        }

        /// Two full pictures take 16 MB. Nobody sees them while a film plays on top.
        func forget() {
            (pictures, dimmers) = ([:], [:])
            if let cache { CVMetalTextureCacheFlush(cache, 0) }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            dial.tick(now)
            guard let pipeline, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
                  let work = queue?.makeCommandBuffer(), let pen = work.makeRenderCommandEncoder(descriptor: pass) else { return }
            let one = picture(dial.receivers[dial.left], now), two = picture(dial.receivers[dial.left + 1], now)
            var air = dial.air
            air.shapeA = one.shape
            air.shapeB = two.shape
            pen.setRenderPipelineState(pipeline)
            pen.setFragmentTexture(one.texture.flatMap(CVMetalTextureGetTexture) ?? nothing, index: 0)
            pen.setFragmentTexture(two.texture.flatMap(CVMetalTextureGetTexture) ?? nothing, index: 1)
            pen.setFragmentBytes(&air, length: MemoryLayout<Air>.stride, index: 0)
            pen.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            pen.endEncoding()
            let kept = Kept(one: one.texture, two: two.texture)
            work.addCompletedHandler { _ in withExtendedLifetime(kept) {} }      // the pictures must live until they're drawn
            work.present(drawable)
            work.commit()
            let open = Set(dial.receivers.values.map(ObjectIdentifier.init))
            pictures = pictures.filter { open.contains($0.key) }
            dimmers = dimmers.filter { open.contains($0.key) }
        }

        private struct Kept: @unchecked Sendable { let one, two: CVMetalTexture? }

        private func picture(_ receiver: Receiver?, _ now: Double) -> (texture: CVMetalTexture?, shape: Float) {
            guard let receiver, let cache else { return (nil, 1.78) }
            let id = ObjectIdentifier(receiver)
            if receiver.look(now), var film = receiver.picture {
                if MADimFlashingLightsEnabled() {
                    let dimmer = dimmers[id] ?? Dimmer()
                    dimmers[id] = dimmer
                    film = dimmer.dim(film, at: now)
                }
                var made: CVMetalTexture?
                CVMetalTextureCacheCreateTextureFromImage(nil, cache, film, nil, .bgra8Unorm, CVPixelBufferGetWidth(film), CVPixelBufferGetHeight(film), 0, &made)
                if let made { pictures[id] = made }
            }
            let shape = receiver.picture.map { Float(CVPixelBufferGetWidth($0)) / Float(max(1, CVPixelBufferGetHeight($0))) } ?? 1.78
            return (pictures[id], shape)
        }
    }
}

/// "Dim Flashing Lights" in the Apple TV's Settings. Apple's player does this by itself; the dial draws its own pictures, so it has to ask.
/// One for each station, because it compares each picture with the ones before.
private final class Dimmer {
    private let eye = MAFlashingLightsProcessor()
    private var pool: CVPixelBufferPool?, size = (0, 0)

    func dim(_ film: CVPixelBuffer, at time: Double) -> CVPixelBuffer {
        guard let from = CVPixelBufferGetIOSurface(film)?.takeUnretainedValue(), eye.canProcessSurface(from) else { return film }
        let wanted = (CVPixelBufferGetWidth(film), CVPixelBufferGetHeight(film))
        if pool == nil || size != wanted {
            size = wanted
            pool = nil
            CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey: CVPixelBufferGetPixelFormatType(film), kCVPixelBufferWidthKey: wanted.0, kCVPixelBufferHeightKey: wanted.1,
                                               kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pool)
        }
        var made: CVPixelBuffer?
        if let pool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) }
        guard let made, let to = CVPixelBufferGetIOSurface(made)?.takeUnretainedValue(), eye.__processSurface(from, outSurface: to, timestamp: time, options: nil).surfaceProcessed else { return film }
        return made
    }
}

// MARK: Remote

/// The thumb on the remote. Sliding turns the dial; every button has one job.
private struct Thumb: UIViewRepresentable {
    let dial: Dial
    let click: () -> Void
    let captions: () -> Void
    let leave: () -> Void

    func makeUIView(context: Context) -> Pad { let pad = Pad(); update(pad); return pad }
    func updateUIView(_ pad: Pad, context: Context) { update(pad) }
    private func update(_ pad: Pad) { pad.dial = dial; pad.jobs = [.select: click, .playPause: click, .downArrow: captions, .upArrow: { dial.wake() }, .menu: leave, .leftArrow: { dial.press(-1) }, .rightArrow: { dial.press(1) }] }

    final class Pad: UIView {
        weak var dial: Dial?
        var jobs: [UIPress.PressType: () -> Void] = [:]
        private var before = 0.0, turning = false
        private var again: Timer?
        override var canBecomeFocused: Bool { true }

        init() {
            super.init(frame: .zero)
            for type in [UIPress.PressType.select, .playPause, .downArrow, .upArrow, .menu, .leftArrow, .rightArrow] {
                let tap = Tap(target: self, action: #selector(pressed))
                tap.type = type
                tap.allowedPressTypes = [NSNumber(value: type.rawValue)]
                addGestureRecognizer(tap)
                // Held down, left and right keep going.
                guard type == .leftArrow || type == .rightArrow else { continue }
                let hold = Hold(target: self, action: #selector(kept))
                hold.type = type
                hold.allowedPressTypes = tap.allowedPressTypes
                hold.minimumPressDuration = 0.4
                addGestureRecognizer(hold)
                tap.require(toFail: hold)
            }
            addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(slid)))
            isAccessibilityElement = true
            accessibilityIdentifier = "dial"
            accessibilityTraits = .adjustable
            accessibilityCustomActions = [UIAccessibilityCustomAction(name: String(localized: "Captions on or off")) { [weak self] _ in self?.jobs[.downArrow]?(); return true }]
        }
        required init?(coder: NSCoder) { fatalError("not used") }

        private final class Tap: UITapGestureRecognizer { var type = UIPress.PressType.select }
        private final class Hold: UILongPressGestureRecognizer { var type = UIPress.PressType.leftArrow }
        @objc private func pressed(_ tap: Tap) { jobs[tap.type]?(); if tap.type == .leftArrow || tap.type == .rightArrow { tell() } }

        @objc private func kept(_ hold: Hold) {
            guard hold.state == .began else { if hold.state != .changed { again?.invalidate() }; return }
            let type = hold.type
            jobs[type]?()
            tell()
            again?.invalidate()
            again = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.jobs[type]?(); self?.tell() } }
        }
        override func willMove(toWindow window: UIWindow?) { super.willMove(toWindow: window); again?.invalidate() }

        /// A thumb that rests or clicks also moves a little, so the dial only turns after a real slide sideways.
        @objc private func slid(_ pan: UIPanGestureRecognizer) {
            let move = pan.translation(in: self)
            switch pan.state {
            case .began: turning = false
            case .changed:
                if !turning {
                    guard abs(move.x) > 35, abs(move.x) > abs(move.y) * 1.5 else { return }
                    (turning, before) = (true, move.x)
                    dial?.hold()
                }
                dial?.turn(by: move.x - before)
                before = move.x
            default:
                if turning { dial?.release(speed: pan.state == .ended ? pan.velocity(in: self).x : 0); tell() }
                // The first Siri Remote has no Down button, so a slide down does the same.
                else if pan.state == .ended, move.y > 200, move.y > abs(move.x) * 2 { jobs[.downArrow]?() }
            }
        }

        // MARK: VoiceOver. It says little: the station and the film, and how it works only once, for someone who hasn't turned the dial yet.

        private static var explained = false
        private var news: Task<Void, Never>?
        private func say(_ what: @escaping () -> String?, after seconds: Double, _ priority: AttributeScopes.AccessibilityAttributes.AnnouncementPriorityAttribute.AnnouncementPriority) {
            news?.cancel()
            guard UIAccessibility.isVoiceOverRunning else { return }
            news = Task {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled, let what = what() else { return }
                var words = AttributedString(what)
                words.accessibilitySpeechAnnouncementPriority = priority
                AccessibilityNotification.Announcement(words).post()
            }
        }
        /// As a hint, VoiceOver would repeat it on every press.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !Self.explained else { return }
            say({ Self.explained = true; return String(localized: "Swipe up or down to tune. Click to watch the film.") }, after: 3, .low)      // it waits for its turn
        }
        /// After a press or a slide, once the dial has come to rest. After a swipe up or down VoiceOver says it by itself.
        private func tell() { say({ [weak self] in self?.dial?.spoken }, after: 0.5, .high) }      // instead of the station before, not after it
        override var accessibilityLabel: String? { get { dial?.spokenName } set {} }
        override var accessibilityValue: String? { get { dial?.spoken } set {} }
        override func accessibilityIncrement() { news?.cancel(); dial?.press(1) }
        override func accessibilityDecrement() { news?.cancel(); dial?.press(-1) }
        override func accessibilityActivate() -> Bool { jobs[.select]?(); return true }
        override func accessibilityPerformEscape() -> Bool { jobs[.menu]?(); return true }
    }
}
