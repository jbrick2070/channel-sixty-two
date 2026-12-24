import SwiftUI

func clockLabel(_ seconds: Double) -> String {
    let s = Int(seconds)
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

// MARK: Handshake

struct HandshakeView: View {
    let director: IntroDirector
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            ForEach(director.calls.calls) { call in
                HStack(spacing: 0) {
                    Circle().fill(call.answer == nil ? .white.opacity(0.2) : call.failed ? .gray : call.answer!.hasPrefix("simulator") ? Theme.yellow : Theme.green)
                        .frame(width: 18, height: 18).padding(.trailing, 24)
                    Text(call.id).foregroundStyle(Theme.green).frame(width: 180, alignment: .leading)
                    Text(call.what).foregroundStyle(Theme.quiet).frame(width: 500, alignment: .leading)
                    if let answer = call.answer {
                        Text(answer).foregroundStyle(call.failed ? .gray : Theme.yellow).transition(.opacity)
                    } else {
                        TimelineView(.periodic(from: .now, by: 0.25)) { t in
                            Text(String(repeating: "·", count: Int(t.date.timeIntervalSinceReferenceDate * 4) % 4 + 1)).foregroundStyle(Theme.quiet)
                        }
                    }
                }
            }
        }
        .font(.system(size: 36, weight: .semibold, design: .monospaced))
        .padding(48)
        .frame(width: 1568, alignment: .leading)
        .background(.black.opacity(0.78), in: .rect(cornerRadius: 22))
        .offset(x: 176, y: 300)
        .opacity(director.happened.contains("hello") ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: director.happened)
        .animation(.easeOut(duration: 0.15), value: director.calls.calls.map(\.answer))
    }
}

// MARK: Captions

struct CaptionsView: View {
    let demo: CaptionsDemo
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Screen(player: demo.reel?.player)
            VStack(alignment: .leading, spacing: 6) {
                Text("Subtitles").font(.system(size: 23, weight: .semibold)).foregroundStyle(.white.opacity(0.65)).padding(.leading, 54).padding(.bottom, 4)
                ForEach(CaptionsDemo.languages, id: \.0) { code, name in
                    let on = demo.language == code
                    HStack(spacing: 14) {
                        Image(systemName: "checkmark").opacity(on ? 1 : 0).frame(width: 30)
                        Text(name)
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(on ? .black : .white)
                    .padding(.horizontal, 14).frame(height: 58)
                    .background(on ? AnyShapeStyle(.white) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 12))
                }
            }
            .padding(20).frame(width: 330)
            .background(.black.opacity(0.66), in: .rect(cornerRadius: 24))
            .padding(28)
        }
    }
}

// MARK: Exact time

struct ClockView: View {
    let demo: ClockDemo
    let director: IntroDirector
    var body: some View {
        TimelineView(.animation) { _ in
            let clock = AtomicClock.shared, holding = director.happened.contains("hold") && !demo.exact
            VStack(spacing: 40) {
                Text(demo.exact ? "Atomic time" : "This Apple TV")
                    .font(.system(size: 42, weight: .semibold)).foregroundStyle(demo.exact ? Theme.yellow : Theme.quiet)
                digits(demo.exact ? clock.now : Date())
                    .font(.system(size: 200, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(demo.exact ? Theme.yellow : Theme.text)
                    .scaleEffect(demo.exact ? 1 : 0.96)
                    .animation(.spring(duration: 0.25, bounce: 0.5), value: demo.exact)
                if demo.exact {
                    Text("corrected by \(Int(abs(clock.offset) * 1000).formatted()) ms, from NIST’s atomic clocks")
                        .font(.system(size: 38, weight: .medium)).foregroundStyle(Theme.text)
                } else {
                    HStack(spacing: 22) {
                        Image(systemName: "phone.fill")
                            .rotationEffect(.degrees(holding || director.calm ? 0 : sin(director.rainTime * 40) * 14))
                        Text(holding ? "On hold… you are caller number 62½" : "Calling…")
                    }
                    .font(.system(size: 38, weight: .medium)).foregroundStyle(Theme.orange)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func digits(_ date: Date) -> Text {
        let time = date.timeIntervalSince1970
        let fraction = Text(String(format: ".%03d", Int((time - time.rounded(.down)) * 1000))).font(.system(size: 110, weight: .bold, design: .rounded))
        return Text("\(Text(date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().second()))\(fraction)")
    }
}

// MARK: The dial

struct ChannelsView: View {
    let demo: ChannelsDemo
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            HStack(spacing: 0) {
                ForEach(demo.tuned) { t in
                    ZStack {
                        AsyncImage(url: t.film.poster) { $0.resizable().scaledToFill() } placeholder: { Color.black }
                        Screen(player: t.reel.player)
                    }
                    .frame(width: IntroView.stage.width, height: IntroView.stage.height).clipped()
                }
            }
            .frame(width: IntroView.stage.width, alignment: .leading)
            .offset(x: -CGFloat(demo.current) * IntroView.stage.width)
            if demo.tuned.indices.contains(demo.current) {
                let t = demo.tuned[demo.current]
                HStack(spacing: 30) {
                    Text(String(format: "%.1f", t.mhz)).font(.system(size: 110, weight: .black, design: .rounded)).foregroundStyle(Theme.yellow).monospacedDigit()
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t.channel.title).font(.system(size: 29, weight: .semibold)).foregroundStyle(Theme.orange)
                        Text(t.film.title).font(.system(size: 42, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                            Text("Now playing, \(clockLabel(t.start + t.reel.seconds)) in").font(.system(size: 31, weight: .medium)).foregroundStyle(Theme.quiet).monospacedDigit()
                        }
                    }
                }
                .padding(.horizontal, 36).padding(.vertical, 18)
                .background(.black.opacity(0.7), in: .rect(cornerRadius: 24))
                .padding(28)
                .id(t.id).transition(.opacity)
            }
        }
        .frame(width: IntroView.stage.width, height: IntroView.stage.height, alignment: .top)
        .clipped()
    }
}

// MARK: Find any line

struct SearchView: View {
    let demo: SearchDemo

    /// The words that were searched for, in yellow.
    private func marked(_ line: String, plain: Bool) -> AttributedString {
        var text = AttributedString("“\(line)”")
        if let found = text.range(of: demo.typed, options: .caseInsensitive) {
            text[found].foregroundColor = plain ? .black : Theme.yellow
            if plain { text[found].backgroundColor = Theme.yellow }
        }
        return text
    }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 20) {
                    Image(systemName: "magnifyingglass")
                    Text(demo.typed + "|")
                    Spacer()
                    Text(demo.typed.count < 2 ? "" : "\(demo.count.formatted()) lines").foregroundStyle(Theme.quiet).monospacedDigit()
                }
                .font(.system(size: 56, weight: .semibold))
                .padding(.horizontal, 36).frame(height: 104).background(.white.opacity(0.12), in: .rect(cornerRadius: 24))
                Text(String(format: "%@ caption lines searched in %.1f ms", demo.lineCount.formatted(), demo.milliseconds))
                    .font(.system(size: 29, weight: .medium)).foregroundStyle(Theme.cyan).padding(.leading, 36).monospacedDigit()
                ForEach(demo.hits) { hit in
                    let picked = hit.filmID == "featured-big-banana-ru" && demo.typed.count == SearchDemo.words.count
                    HStack(spacing: 26) {
                        Text(clockLabel(hit.start)).monospacedDigit().frame(width: 130, alignment: .trailing).foregroundStyle(picked ? .black : Theme.yellow)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(marked(hit.text, plain: picked)).font(.system(size: 34, weight: .semibold)).lineLimit(1)
                            Text(hit.filmTitle).font(.system(size: 25)).opacity(0.75).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(picked ? .black : .white)
                    .padding(.horizontal, 24).frame(height: 92)
                    .background(picked ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.05)), in: .rect(cornerRadius: 18))
                }
                Spacer(minLength: 0)
            }
            .padding(EdgeInsets(top: 100, leading: 90, bottom: 20, trailing: 90))
            .foregroundStyle(.white)
            Screen(player: demo.reel?.player)
                .overlay(alignment: .topTrailing) {
                    Text(clockLabel(demo.chosen?.start ?? 0)).font(.system(size: 56, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.yellow)
                        .padding(.horizontal, 24).padding(.vertical, 8).background(.black.opacity(0.66), in: .capsule).padding(28)
                }
                .opacity(demo.opened ? 1 : 0).scaleEffect(demo.opened ? 1 : 0.7)
        }
    }
}

// MARK: Resume

struct ResumeView: View {
    let demo: ResumeDemo
    let director: IntroDirector
    var body: some View {
        HStack(alignment: .center, spacing: 56) {
            room("Living room", icon: "sofa.fill", on: !demo.crashed) {
                ZStack {
                    Screen(player: demo.livingRoom?.player)
                    if demo.crashed { Shatter(since: director.script.time("resume", "crash"), director: director) }
                }
            }
            room("Bedroom", icon: "bed.double.fill", on: demo.resumed) {
                Screen(player: demo.bedroom?.player).opacity(demo.resumed ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay { if demo.crashed && !demo.resumed { Escape(director: director) } }
    }

    private func room(_ name: String, icon: String, on: Bool, @ViewBuilder picture: () -> some View) -> some View {
        VStack(spacing: 22) {
            picture().frame(width: 700, height: 394).background(.black).clipShape(.rect(cornerRadius: 8))
                .padding(12).background(Color(white: 0.1), in: .rect(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(on ? Theme.yellow : .white.opacity(0.2), lineWidth: 3))
                .shadow(color: on ? Theme.cyan.opacity(0.35) : .clear, radius: 50)
            HStack(spacing: 14) {
                Image(systemName: icon)
                Text(name)
                if demo.crashed, name == "Living room" || on { Text(clockLabel(ResumeDemo.clipStart + demo.saved)).monospacedDigit().foregroundStyle(Theme.yellow) }
            }
            .font(.system(size: 38, weight: .semibold)).foregroundStyle(on ? .white : Theme.quiet)
        }
    }
}

/// One pixel of ½ survives the crash and jumps to the other television. It lands as the film resumes.
private struct Escape: View {
    let director: IntroDirector
    var body: some View {
        TimelineView(.animation) { _ in
            let leaves = director.script.time("resume", "crash") + 0.45, lands = director.script.time("resume", "resume")
            let t = (director.time - leaves) / (lands - leaves)
            if t > 0 {
                let x = 620 + (1190 - 620) * min(1, t), y = 400 - sin(min(1, t) * .pi) * 190
                ZStack {
                    ForEach(1..<6) { i in
                        let back = max(0, t - Double(i) * 0.05)
                        Rectangle().fill(Theme.yellow.opacity(0.5 - Double(i) * 0.08)).frame(width: 26, height: 26)
                            .position(x: 620 + 570 * min(1, back), y: 400 - sin(min(1, back) * .pi) * 190)
                    }
                    Rectangle().fill(Theme.yellow).frame(width: 34, height: 34).shadow(color: Theme.yellow, radius: 14).position(x: x, y: y)
                }
                .opacity(director.calm ? 0 : 1)
            }
        }
    }
}

/// ½'s crash: the picture falls apart into blocks. Clearly a joke, and over in a second.
private struct Shatter: View {
    let since: Double
    let director: IntroDirector
    var body: some View {
        TimelineView(.animation) { _ in
            let t = director.time - since
            ZStack {
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(min(director.calm ? 0.8 : 1, t * 2.4))))
                    guard !director.calm else { return }      // Reduce Motion: only darker, nothing falls
                    let side = size.width / 24
                    for i in 0..<24 * 14 where CodeRain.random(i) < 0.5 {
                        let fall = max(0, t - CodeRain.random(i * 3) * 0.3)
                        let y = Double(i / 24) * side + fall * fall * 1400
                        guard y < size.height else { continue }
                        context.fill(Path(CGRect(x: Double(i % 24) * side, y: y, width: side, height: side)), with: .color(Color(hue: CodeRain.random(i * 5), saturation: 0.8, brightness: 0.9)))
                    }
                }
                if t > 0.25 {
                    VStack(spacing: 14) {
                        PixelText(text: "½ HAS STOPPED", pixel: 4, size: 14, maxWidth: 690, time: 0)
                        PixelText(text: "THE OTHER ½ IS FINE", pixel: 3, size: 12, maxWidth: 690, time: 0)
                    }
                }
            }
        }
    }
}

// MARK: Speed round

struct SpeedView: View {
    let demo: SpeedDemo
    let director: IntroDirector
    private let size = IntroView.stage.size
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            switch demo.part {
            case .chapters:
                Screen(player: demo.film?.player, fill: true)
                HStack(spacing: 20) {
                    ForEach(Array(SpeedDemo.chapters.enumerated()), id: \.offset) { i, c in
                        let on = i == demo.chapter
                        VStack(alignment: .leading) { Text("Chapter \(i + 1)").font(.system(size: 25)).opacity(0.8); Text(c.title).font(.system(size: 36, weight: .bold)) }
                            .foregroundStyle(on ? .black : .white).padding(24).frame(width: 440, alignment: .leading)
                            .background(on ? AnyShapeStyle(.white) : AnyShapeStyle(.black.opacity(0.6)), in: .rect(cornerRadius: 18))
                            .scaleEffect(on ? 1.05 : 1)
                    }
                }
                .frame(maxWidth: .infinity).padding(.bottom, 44)
            case .rewind:
                TimelineView(.animation) { _ in
                    let t = director.time - director.script.time("speed", "rewind"), shots = demo.strip, last = Double(shots.count - 1)
                    let at = max(0, last - t * 4), now = max(0, last - (t * 4).rounded(.down))      // the strip steps 4 times a second: sliding would flash
                    ZStack(alignment: .bottom) {
                        if let back = shots.last { Image(uiImage: back).resizable().scaledToFill().frame(width: size.width, height: size.height).blur(radius: 14).opacity(0.6) }
                        HStack(spacing: 16) {
                            ForEach(Array(shots.enumerated()), id: \.offset) { i, shot in
                                Image(uiImage: shot).resizable().frame(width: 480, height: 270).clipShape(.rect(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white, lineWidth: Double(i) == now ? 6 : 0))
                                    .scaleEffect(Double(i) == now ? 1.25 : 1).zIndex(Double(i) == now ? 1 : 0)
                            }
                        }
                        .offset(x: size.width / 2 - 240 - now * 496).frame(width: size.width, alignment: .leading).padding(.bottom, 330)
                        HStack(spacing: 24) {
                            Image(systemName: "backward.fill")
                            Text(clockLabel(ResumeDemo.clipStart + at * 0.4)).monospacedDigit()
                            Capsule().fill(.white.opacity(0.3)).frame(width: 900, height: 12)
                                .overlay(alignment: .leading) { Capsule().fill(Theme.yellow).frame(width: 900 * at / Double(max(1, shots.count - 1)), height: 12) }
                        }
                        .font(.system(size: 44, weight: .bold)).foregroundStyle(.white).padding(.bottom, 90)
                    }
                    .frame(width: size.width, height: size.height).clipped()
                }
            case .next:
                Screen(player: demo.next?.player, fill: true)
                HStack(spacing: 22) {
                    Image(systemName: "forward.end.fill")
                    VStack(alignment: .leading) { Text("Next in Festival Selections").font(.system(size: 25)).opacity(0.8); Text("Deja-Vu").font(.system(size: 44, weight: .bold)) }
                }
                .font(.system(size: 40)).foregroundStyle(.white).padding(26).background(.black.opacity(0.66), in: .rect(cornerRadius: 22)).padding(36)
            case .corner:
                Shelf(director: director)
                Screen(player: demo.next?.player, fill: true)
                    .clipShape(.rect(cornerRadius: demo.inCorner ? 20 : 0))
                    .frame(width: demo.inCorner ? 520 : size.width, height: demo.inCorner ? 292 : size.height)
                    .shadow(color: .black, radius: 24)
                    .padding(demo.inCorner ? 34 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Rows of real films, as on Home.
private struct Shelf: View {
    let director: IntroDirector
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Spacer()
            ForEach(["half", "sixtyTwo"], id: \.self) { list in
                Text(list == "half" ? "My List" : "Watch next").font(.system(size: 34, weight: .bold)).foregroundStyle(.white).padding(.leading, 50)
                HStack(spacing: 28) {
                    ForEach(Posters.films(list, in: director.feed).prefix(5)) { film in
                        Posters.image(film.id).resizable().frame(width: 340, height: 191).clipShape(.rect(cornerRadius: 14))
                    }
                }.padding(.leading, 50)
            }
        }
        .padding(.bottom, 40)
        .frame(width: IntroView.stage.width, height: IntroView.stage.height, alignment: .leading).clipped()
    }
}

// MARK: Watch together

struct TogetherView: View {
    let demo: TogetherDemo
    var body: some View {
        HStack(spacing: 44) {
            home("Los Angeles", demo.mine, says: nil)
            home("Montréal", demo.theirs, says: "pause.fill")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func home(_ place: String, _ reel: Reel?, says: String?) -> some View {
        VStack(spacing: 24) {
            Screen(player: reel?.player).frame(width: 716, height: 403).clipShape(.rect(cornerRadius: 10))
                .overlay { if demo.paused { Image(systemName: "pause.fill").font(.system(size: 130)).foregroundStyle(.white).shadow(color: .black, radius: 16) } }
                .padding(12).background(Color(white: 0.1), in: .rect(cornerRadius: 18))
            HStack(spacing: 14) {
                Image(systemName: "person.crop.circle.fill")
                Text(place)
                if demo.paused, says != nil { Text("paused").foregroundStyle(Theme.yellow) }
                Spacer()
                TimelineView(.animation) { _ in
                    Text(String(format: "7:%05.2f", 4.5 + (reel?.seconds ?? 0))).monospacedDigit().foregroundStyle(Theme.yellow)
                }
            }
            .font(.system(size: 38, weight: .semibold)).foregroundStyle(.white).frame(width: 716)
        }
    }
}

// MARK: Live

struct OnAirView: View {
    let demo: OnAirDemo
    var body: some View {
        let live = demo.cards.first?.live == true
        ZStack(alignment: .topTrailing) {
        (live ? Posters.testCard : Posters.image(OnAirDemo.highlighted)).resizable().scaledToFill().frame(width: live ? 960 : 1080, height: live ? 540 : 608)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: live ? 0.12 : 0.45)], startPoint: .leading, endPoint: .trailing))
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .id(live).transition(.opacity)
        VStack(alignment: .leading, spacing: 34) {
            Spacer()
            HStack(spacing: 22) {
                if live { OnAirBadge().scaleEffect(1.5, anchor: .leading).padding(.trailing, 70).transition(.scale.combined(with: .opacity)) }
                Text(live ? "Live now" : "Christmas Yokai").font(.system(size: 64, weight: .bold)).foregroundStyle(.white)
            }
            Text(live ? "Example: the card appears by itself\nwhen a show starts." : "3 min · English · Captions").font(.system(size: 31, weight: .medium)).foregroundStyle(Theme.quiet)
            Text("Featured").font(.system(size: 36, weight: .bold)).foregroundStyle(.white).padding(.top, 30)
            HStack(spacing: 38) {
                ForEach(demo.cards) { card in
                    let focused = card.id == OnAirDemo.highlighted
                    ZStack(alignment: .topLeading) {
                        if card.live {
                            Posters.testCard.resizable().scaledToFill()
                            OnAirBadge().padding(14)
                        } else {
                            Posters.image(card.id).resizable()
                        }
                    }
                    .frame(width: 390, height: 219).clipShape(.rect(cornerRadius: 16))
                    .scaleEffect(focused ? 1.12 : 1)
                    .shadow(color: .black.opacity(focused ? 0.8 : 0), radius: 30, y: 20)
                    .zIndex(focused ? 1 : 0)
                    .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .frame(height: 260, alignment: .leading)
        }
        .padding(.leading, 60).padding(.bottom, 70)
        .frame(width: IntroView.stage.width, height: IntroView.stage.height, alignment: .leading)
        }
        .frame(width: IntroView.stage.width, height: IntroView.stage.height).clipped()
    }
}

struct OnAirBadge: View {
    var body: some View {
        Text("ON AIR").font(.system(size: 27, weight: .heavy)).foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 7).background(Theme.onAir, in: .rect(cornerRadius: 10))
            .accessibilityLabel("On air now")
    }
}

// MARK: Just ask

struct AskView: View {
    let demo: AskDemo
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Screen(player: demo.found == nil ? demo.preview?.player : demo.film?.player, fill: true)
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            if let film = demo.found {
                VStack(alignment: .leading, spacing: 8) {
                    Text(film.title).font(.system(size: 76, weight: .bold)).foregroundStyle(.white)
                    Text("\(film.lengthLabel) · \(film.category)").font(.system(size: 34, weight: .medium)).foregroundStyle(Theme.quiet)
                }
                .padding(56).transition(.opacity)
            } else {
                HStack(spacing: 26) {
                    Image(systemName: "waveform").symbolEffect(.variableColor.iterative, isActive: demo.words > 0).foregroundStyle(Theme.cyan)
                    Text(AskDemo.request.split(separator: " ").prefix(demo.words).joined(separator: " ")).foregroundStyle(.white)
                }
                .font(.system(size: 60, weight: .semibold))
                .padding(.horizontal, 40).frame(height: 116).background(.black.opacity(0.66), in: .capsule)
                .frame(maxWidth: .infinity).padding(.bottom, 80)
                .opacity(demo.words > 0 ? 1 : 0)
            }
        }
    }
}

// MARK: Your own list

/// A card with two sides. Only the side that faces the viewer is drawn.
private struct Turning<Front: View, Back: View>: View, @MainActor Animatable {
    var angle: Double
    let front: Front
    let back: Back
    var animatableData: Double { get { angle } set { angle = newValue } }
    var body: some View {
        ZStack {
            if angle < 90 { front } else { back.rotation3DEffect(.degrees(180), axis: (0, 1, 0)) }
        }
        .rotation3DEffect(.degrees(angle), axis: (0, 1, 0), perspective: 0.4)
    }
}

struct ListView: View {
    let demo: ListDemo
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        let mine = demo.viewer == .sixtyTwo
        VStack(alignment: .leading, spacing: 44) {
            HStack(spacing: 20) {
                Text(mine ? "62" : "½").font(.system(size: 40, weight: .black, design: mine ? .monospaced : .rounded)).foregroundStyle(.black)
                    .frame(width: 84, height: 84).background(mine ? Theme.green : Theme.yellow, in: .circle)
                Text("My List").font(.system(size: 60, weight: .bold)).foregroundStyle(.white)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(332), spacing: 34), count: 4), spacing: 34) {
                ForEach(0..<8, id: \.self) { i in
                    if calm {
                        ZStack { face(.sixtyTwo, i).opacity(mine ? 1 : 0); face(.half, i).opacity(mine ? 0 : 1) }
                            .animation(.easeInOut(duration: 0.4), value: demo.viewer)
                    } else {
                        Turning(angle: mine ? 0 : 180, front: face(.sixtyTwo, i), back: face(.half, i))
                            .animation(.easeInOut(duration: 0.4).delay(Double(i) * 0.05), value: demo.viewer)
                    }
                }
            }
        }
        .frame(width: 4 * 332 + 3 * 34)
        .padding(.top, 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func face(_ viewer: ListDemo.Viewer, _ i: Int) -> some View {
        let films = demo.lists[viewer] ?? []
        if films.indices.contains(i) {
            VStack(alignment: .leading, spacing: 8) {
                Posters.image(films[i].id).resizable().frame(width: 332, height: 187).clipShape(.rect(cornerRadius: 14))
                Text(films[i].title).font(.system(size: 25, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
            }.frame(width: 332)
        }
    }
}

// MARK: Easy to read

struct ReadView: View {
    let demo: ReadDemo
    private static let sizes: [DynamicTypeSize] = [.large, .accessibility1, .accessibility5]

    var body: some View {
        ZStack(alignment: .leading) {
            Posters.image("featured-doorbell-under-fifth-avenue").resizable().scaledToFill()
                .frame(width: IntroView.stage.width, height: IntroView.stage.height).blur(radius: 24).clipped().opacity(0.28)
            page(textSize: Self.sizes[demo.step]).padding(.horizontal, 90).padding(.top, 60)
        }
        .frame(width: IntroView.stage.width, height: IntroView.stage.height, alignment: .leading)
    }

    // intro:begin read
    /// The top of Home, at the text size the viewer chose for their Apple TV.
    private func page(textSize: DynamicTypeSize) -> some View {
        VStack(alignment: .leading, spacing: 28) {
            Text("The Doorbell Under Fifth Avenue").font(.title2.bold())
            Text("35 min · English · Captions").font(.callout.bold()).foregroundStyle(Theme.orange)
            Text("Three ice cubes, a two-note doorbell, and someone waiting since five o’clock.").font(.callout)
            Label("Turn the dial", systemImage: "antenna.radiowaves.left.and.right").font(.callout.weight(.medium))
                .padding(.horizontal, 36).padding(.vertical, 14).background(.white.opacity(0.2), in: .capsule)
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(textSize)
    }
    // intro:end
}

// MARK: One channel

struct FinaleView: View {
    let director: IntroDirector

    // intro:begin finale
    static let sixtyTwo = 62.0
    static let half = 0.5
    static let channel = sixtyTwo + half
    // intro:end

    private static let rest = "ALSO ON BOARD: MENUS IN NINE LANGUAGES ★ TWO FILMS AT ONCE ★ VOICEOVER ★ GREETINGS TO ALL NIGHT OWLS"

    var body: some View {
        TimelineView(.animation) { _ in
            let asked = director.script.time("finale", "which"), slam = director.script.time("finale", "slam") - asked, t = director.time - asked, after = t - slam
            ZStack(alignment: .topLeading) {
                if after < 0 {
                    Screen(player: director.finale.reel?.player, fill: true).frame(width: 1920, height: 1080)
                    LinearGradient(stops: [.init(color: .black.opacity(0.1), location: 0.5), .init(color: .black.opacity(0.7), location: 0.85)], startPoint: .top, endPoint: .bottom)
                    Color.black.opacity(0.45 * min(1, max(0, t / 0.4)))
                    if t >= 0 {
                        let near = director.calm ? 0 : pow(max(0, t / slam), 3)
                        Text("62").font(.system(size: 420, weight: .black, design: .monospaced)).foregroundStyle(Theme.green)
                            .shadow(color: .black, radius: 20).position(x: 380 + near * 400, y: 330)
                        PixelText(text: "½", pixel: 22, size: 18, time: director.time).position(x: 1540 - near * 250, y: 330)
                        if t > slam - 0.75 {
                            Text("+").font(.system(size: 190, weight: .black, design: .monospaced)).foregroundStyle(.white).shadow(color: .black, radius: 12)
                                .position(x: 1000 + near * 60, y: 330)
                        }
                        PixelText(text: director.half?.text ?? "", pixel: 4, size: 16, maxWidth: 1700, time: director.time).frame(width: 1920).offset(y: 590)
                    }
                } else {
                    (director.happened.contains("home") ? Posters.emptyCard : Posters.testCard).resizable().frame(width: 1920, height: 1080)
                        .scaleEffect(director.calm ? 1 : 1 + 0.12 * exp(-after * 7))
                        .accessibilityLabel("Channel \(Self.channel.formatted())")
                    Color.white.opacity(director.calm ? 0 : max(0, 1 - after * 3.5))
                    Group {
                        if director.calm {
                            Text(Self.rest).font(.system(size: 34, weight: .black, design: .monospaced)).foregroundStyle(Theme.yellow).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 90)
                        } else {
                            WaveText(text: Self.rest, time: after)
                        }
                    }
                    .frame(width: 1920, height: 150).background(.black.opacity(0.82)).offset(y: 930)
                    HStack {
                        Text((director.sixtyTwo?.text ?? "") + (director.sixtyTwo?.text == "ACK" ? "▮" : "")).font(.system(size: 84, weight: .bold, design: .monospaced)).foregroundStyle(Theme.green).shadow(color: .black, radius: 6).shadow(color: .black, radius: 6)
                        Spacer()
                        PixelText(text: director.half?.text ?? "", pixel: 6, size: 16, time: director.time)
                    }
                    .frame(width: 1660, height: 120).offset(x: 130, y: 770)
                }
            }
            .frame(width: 1920, height: 1080, alignment: .topLeading)
        }
    }
}

/// The classic: text that rides a wave.
private struct WaveText: View {
    let text: String
    let time: Double
    var body: some View {
        Canvas { context, size in
            let step = 31.0
            for (i, letter) in text.enumerated() {
                let x = size.width - time * 900 + Double(i) * step
                guard x > -step, x < size.width + step else { continue }
                let y = size.height / 2 + sin(x / 150 + time * 5) * 34
                let spot = CGPoint(x: x, y: y)
                let glyph = Text(String(letter)).font(.system(size: 50, weight: .black, design: .monospaced))
                context.draw(glyph.foregroundStyle(.black), at: CGPoint(x: spot.x + 4, y: spot.y + 4))
                context.draw(glyph.foregroundStyle(Theme.yellow), at: spot)
            }
        }
    }
}
