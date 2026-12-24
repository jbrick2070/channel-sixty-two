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
            Glass(dial: dial, captionsOn: showCaptions).opacity(dial.awake ? 1 : 0).animation(.easeOut(duration: 0.5), value: dial.awake)
            if showCaptions, let captions { CaptionLines(dial: dial, captions: captions, calm: calm) }
            StationLogo()
            Thumb(dial: dial, click: click, captions: { showCaptions.toggle(); dial.wake() }, leave: leave)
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

    private func receive(_ on: Bool) { if on { dial.start(calm: calm) } else { dial.stopReceiving() } }

    /// On a station: this film from this second, in Apple's own player. On a half: the other film comes to the front.
    private func click() {
        switch dial.chosen {
        case .station(let i): if let on = dial.onNow(i) { playing = Moment(film: on.film, position: on.position) }
        case .half:
            dial.swap()
            if let film = dial.inFront { AccessibilityNotification.Announcement("In front: \(film.title)").post() }
        }
    }
}

struct Moment: Identifiable, Equatable { let film: Film; let position: Double; var id: String { film.id } }

// MARK: The dial

/// A strip of lit glass with every station on it. It goes away when nobody turns the dial.
private struct Glass: View {
    let dial: Dial
    let captionsOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            HStack(alignment: .center, spacing: 56) {
                TimelineView(.animation(paused: !dial.awake)) { _ in
                    HStack(alignment: .lastTextBaseline, spacing: 14) {
                        Text(String(format: "%.2f", dial.mhz)).font(.system(size: 124, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.yellow)
                        Text("MHz").font(.system(size: 34, weight: .semibold)).foregroundStyle(Theme.orange)
                    }
                }
                .frame(width: 480, alignment: .leading)
                words.frame(maxWidth: .infinity, alignment: .leading)
            }
            Scale(dial: dial).frame(height: 92)
            HStack(spacing: 44) {
                Label("Slide or press to tune", systemImage: "arrow.left.and.right")
                if case .half = dial.stop { Label("Click to swap", systemImage: "circle.lefthalf.filled") } else { Label("Click to watch this film", systemImage: "play.fill") }
                Label(captionsOn ? "Down: captions off" : "Down: captions on", systemImage: "captions.bubble")
            }
            .font(.system(size: 26, weight: .medium)).foregroundStyle(Theme.quiet)
        }
        .padding(.horizontal, 120).padding(.bottom, 60).padding(.top, 170)
        .frame(width: 1920)
        .background(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.82), location: 0.4), .init(color: .black.opacity(0.9), location: 1)], startPoint: .top, endPoint: .bottom))
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private var words: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 8) {
                switch dial.stop {
                case .station(let i):
                    let on = dial.onNow(i)
                    line(dial.stations[i].channel.title, on?.film.title ?? "", dial.silent ? "No signal. Still listening." : on.map { "On air now, \(clock($0.position)) of \(clock($0.film.seconds ?? 0))" } ?? "")
                case .half(let i):
                    Text(dial.silent ? "No signal. Still listening." : "The half: two films, one picture, only right now").font(.system(size: 31, weight: .semibold)).foregroundStyle(Theme.orange).lineLimit(1)
                    ForEach([i, i + 1], id: \.self) { n in
                        Text(dial.onNow(n)?.film.title ?? "").font(.system(size: 38, weight: .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
            }
        }
    }

    private func line(_ over: String, _ title: String, _ under: String) -> some View {
        Group {
            Text(over).font(.system(size: 31, weight: .semibold)).foregroundStyle(Theme.orange).lineLimit(1)
            Text(title).font(.system(size: 44, weight: .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            Text(under).font(.system(size: 29, weight: .medium)).foregroundStyle(Theme.quiet).monospacedDigit().lineLimit(1)
        }
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// The scale and its needle.
private struct Scale: View {
    let dial: Dial
    var body: some View {
        TimelineView(.animation(paused: !dial.awake)) { _ in
            let now = dial.mhz      // read here, so the canvas is drawn again when it changes
            Canvas { context, size in
                let first = dial.stations[0].mhz, range = dial.stations.last!.mhz - first, edge = 40.0
                func x(_ mhz: Double) -> Double { edge + (mhz - first) / range * (size.width - edge * 2) }
                for (i, station) in dial.stations.enumerated() {
                    let near = max(0, 1 - abs(station.mhz - now) / Dial.step), at = x(station.mhz)
                    context.fill(Path(CGRect(x: at - 2, y: 0, width: 4, height: 34)), with: .color(Theme.yellow.opacity(0.55 + near * 0.45)))
                    context.draw(Text(station.mhz == 62.5 ? "62½" : String(format: "%.1f", station.mhz)).font(.system(size: 28, weight: station.mhz == 62.5 ? .black : .semibold)).foregroundStyle(near > 0.5 || station.mhz == 62.5 ? Theme.yellow : Theme.quiet), at: CGPoint(x: at, y: 62))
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
    private var index: CaptionIndex?
    private var known: [URL: [(start: Double, text: String)]] = [:]

    init(feed: Feed) {
        names = feed.rows.flatMap(\.films).reduce(into: [:]) { $0[$1.stream, default: []].insert($1.id) }
        Task { index = await Task.detached { CaptionIndex() }.value }
    }

    func line(of film: Film?, at seconds: Double) -> String {
        guard let film, let index else { return "" }
        let lines = known[film.stream] ?? {
            // Two kinds of written Chinese: "zht" is the traditional one.
            let mine = Locale.preferredLanguages.flatMap { $0.hasPrefix("zh-Hant") ? ["zht", "zh"] : [String($0.prefix(2))] } + ["en"]
            let found = index.lines(of: names[film.stream] ?? [film.id], languages: mine)
            known[film.stream] = found
            return found
        }()
        guard let line = lines.last(where: { $0.start <= seconds }), seconds - line.start < 6 else { return "" }
        return line.text
    }
}

/// On a station, one caption in the middle. On a half, both films speak, side by side.
private struct CaptionLines: View {
    let dial: Dial
    let captions: DialCaptions
    let calm: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !dial.running)) { tick in
            let air = dial.air, beat = Int(tick.date.timeIntervalSinceReferenceDate * 12)
            ZStack {
                caption(dial.left, strength: air.a, other: air.b, side: -1, beat)
                caption(dial.left + 1, strength: air.b, other: air.a, side: 1, beat)
            }
            .offset(y: dial.awake ? 60 : 400)
        }
        .animation(.easeOut(duration: 0.4), value: dial.awake)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func caption(_ i: Int, strength: Float, other: Float, side: Double, _ beat: Int) -> some View {
        let receiver = dial.receivers[i], text = strength > 0.05 ? captions.line(of: receiver?.film, at: receiver?.seconds ?? 0) : ""
        if !text.isEmpty {
            let shared = Double(min(1, other * 2))
            Text(calm ? text : Self.torn(text, by: Double(dial.air.snow), beat))
                .font(.system(size: 44, weight: .semibold)).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(3)
                .padding(.horizontal, 22).padding(.vertical, 10)
                .background(Theme.captionBox, in: .rect(cornerRadius: 12))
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
            pictures = [:]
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
        }

        private struct Kept: @unchecked Sendable { let one, two: CVMetalTexture? }

        private func picture(_ receiver: Receiver?, _ now: Double) -> (texture: CVMetalTexture?, shape: Float) {
            guard let receiver, let cache else { return (nil, 1.78) }
            let id = ObjectIdentifier(receiver)
            if receiver.look(now), let film = receiver.picture {
                var made: CVMetalTexture?
                CVMetalTextureCacheCreateTextureFromImage(nil, cache, film, nil, .bgra8Unorm, CVPixelBufferGetWidth(film), CVPixelBufferGetHeight(film), 0, &made)
                if let made { pictures[id] = made }
            }
            let shape = receiver.picture.map { Float(CVPixelBufferGetWidth($0)) / Float(max(1, CVPixelBufferGetHeight($0))) } ?? 1.78
            return (pictures[id], shape)
        }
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
            accessibilityLabel = "Dial"
            accessibilityIdentifier = "dial"
            accessibilityTraits = .adjustable
            accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Captions on or off") { [weak self] _ in self?.jobs[.downArrow]?(); return true }]
            accessibilityHint = "Swipe up or down to tune. Click to watch the film, or to swap two films. Press Down for captions."
        }
        required init?(coder: NSCoder) { fatalError("not used") }

        private final class Tap: UITapGestureRecognizer { var type = UIPress.PressType.select }
        private final class Hold: UILongPressGestureRecognizer { var type = UIPress.PressType.leftArrow }
        @objc private func pressed(_ tap: Tap) { jobs[tap.type]?() }

        @objc private func kept(_ hold: Hold) {
            guard hold.state == .began else { if hold.state != .changed { again?.invalidate() }; return }
            let type = hold.type
            jobs[type]?()
            again?.invalidate()
            again = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.jobs[type]?() } }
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
                if turning { dial?.release(speed: pan.state == .ended ? pan.velocity(in: self).x : 0) }
                // The first Siri Remote has no Down button, so a slide down does the same.
                else if pan.state == .ended, move.y > 200, move.y > abs(move.x) * 2 { jobs[.downArrow]?() }
            }
        }

        override var accessibilityValue: String? { get { dial?.spoken } set {} }
        override func accessibilityIncrement() { dial?.press(1) }
        override func accessibilityDecrement() { dial?.press(-1) }
        override func accessibilityActivate() -> Bool { jobs[.select]?(); return true }
    }
}
