' Channel 62 1/2, live. Your Roku draws every picture of this show itself, while the song plays.
' Every number on the screen is measured at that moment. The parts between '@show and '@end are
' also shown on the screen: a line lights up when it has just run (that is what LiveRan is for).

' The channel's own screen stays open underneath. It must not be touched until this function is done.
' o.channelPort: the channel's messages. They are kept for it, and a deep link ends the show.
function LiveShow(o as Object) as Object
    g = LiveSetup(o)
    if not g.on then return { started: false, held: [] }
    LiveLoad(g)
    LiveStart(g)
    while g.on
        LiveListen(g)
        if g.on then LiveFrame(g)
    end while
    g.player.Stop()
    if g.textures <> invalid then g.textures.Cleanup()
    result = { started: true, held: g.held, frames: g.frames, late: g.late, limit: g.limit, taps: g.taps, good: g.good, offs: g.offs, mean: g.workSum / LiveMax(1, g.frames), worst: g.worst, clock: g.clockOff, scenes: g.stats, ended: g.ended }
    g.screen = invalid
    return result
end function

function LiveSetup(o as Object) as Object
    g = { on: true, o: o, held: [], look: 0, filmUrl: "https://jbrick2070.github.io/channel-sixty-two/live/film-1-", t: -1.0, dt: 0.016, b: -1, p: 0.0, kick: 0.0, base: 0.0, playing: false, paused: false, ended: false }
    g.append({ frames: 0, late: 0, lag: 0.0, n: 0, shown: 0, most: 0, work: 0.0, workSum: 0.0, worst: 0, scene: -1, sceneAt: 0.0, taps: 0, good: 0, offs: [], memory: 0, stats: [] })
    g.append({ me: 0, you: 0, hitB: -1, padL: 300.0, padR: 300.0, byHand: 0.0, up: false, down: false, many: 40, limit: 0, testB: -1, turn: 0.0, wordsB: -1, extra: 0, mostExtra: 0, hasFilm: false, powerAt: 0.0, flight: [] })
    g.append({ calls: {}, best: 0, nextCall: 0, filmTries: 0, clockOff: invalid, logs: [], line: 0, cut: 0, slide: 0.0, codeY: 0.0, ran: [], heat: {}, msg: invalid, more: "", msgAt: -9.0 })
    if o.film <> invalid then g.filmUrl = o.film
    g.port = CreateObject("roMessagePort")
    g.screen = CreateObject("roScreen", true, 1280, 720)
    if g.screen = invalid
        g.on = false
        return g
    end if
    g.screen.SetMessagePort(g.port)
    g.screen.SetAlphaEnable(true)
    g.s = g.screen
    if o.capture <> invalid then g.s = CreateObject("roBitmap", { width: 1280, height: 720, alphaEnable: true })
    g.clock = CreateObject("roTimespan")
    g.work1 = CreateObject("roTimespan")
    g.whole = CreateObject("roTimespan")
    g.monitor = CreateObject("roAppMemoryMonitor")
    g.player = CreateObject("roAudioPlayer")
    g.player.SetMessagePort(g.port)
    g.player.AddContent({ url: "pkg:/media/live.m4a", streamFormat: "m4a" })
    g.color = [&hEBE61EFF, &h24D4E6FF, &h30D940FF, &hE040E0FF, &hE64B3CFF, &h6478EBFF, &hEBEBEBFF]
    g.titles = ["Calling our servers", "Pong, on the beat", "How much can your Roku draw?", "The music video, made of code", "Everybody!", "The music video, made of code", "Pong, twice as fast", "All of it at once"]
    g.starts = [0.0, 7.15, 19.5, 26.6, 44.35, 51.45, 63.0, 70.9]
    g.parts = ["answer", "pong", "test", "picture", "words", "picture", "pong", "words"]
    g.asks = [
        { name: "channel list", url: "https://jbrick2070.github.io/channel-sixty-two/feed-v2.json" }
        { name: "video server", url: "https://vz-7a3163dd-09e.b-cdn.net/bbaf4089-b109-4194-b667-c70340e54185/playlist.m3u8" }
    ]
    return g
end function

' ---------------------------------------------------------------- getting ready
sub LiveLoad(g as Object)
    LiveWait(g, tr("Tuning in"))
    pic = "pkg:/images/live/"
    g.song = ParseJson(ReadAsciiFile("pkg:/data/live/song.json"))
    g.code = ParseJson(ReadAsciiFile("pkg:/data/live/code.json"))
    g.small = LiveLetters(pic + "small.png", 9, 18)
    g.letters = LiveLetters(pic + "letters.png", 12, 24)
    g.logo = CreateObject("roBitmap", pic + "logo.png")
    g.logoBig = CreateObject("roBitmap", pic + "logo_big.png")
    sheet = CreateObject("roBitmap", pic + "digits.png")
    g.digits = []
    for i = 0 to 12
        g.digits.push(CreateObject("roRegion", sheet, i * 34, 0, 34, 60))
    end for
    sheet = CreateObject("roBitmap", pic + "flowers.png")
    g.f24 = []
    g.f40 = []
    g.f72 = []
    for i = 0 to 7
        g.f24.push(CreateObject("roRegion", sheet, i * 24, 0, 24, 24))
        g.f40.push(CreateObject("roRegion", sheet, i * 40, 24, 40, 40))
        g.f72.push(CreateObject("roRegion", sheet, i * 72, 64, 72, 72))
    end for
    g.film = []
    g.sheets = []
    g.filmAsks = {}
    LiveAskFilm(g, 0)
    LiveWait(g, tr("Reading my own code"))
    LiveMakeCode(g)
    LiveMakeWords(g)
    ' a sine table, flight paths and flowers in the air
    g.sn = []
    g.cs = []
    g.rad = []
    for i = 0 to 1023
        g.sn.push(Sin(i * 0.00613592))
        g.cs.push(Cos(i * 0.00613592))
    end for
    for i = 0 to 255
        g.rad.push(90.0 + ((i * 97) mod 256) * 1.9)
    end for
    g.spread = []
    for i = 0 to 199
        g.spread.push([Rnd(1300), Rnd(760)])
    end for
    g.air = []
    for i = 0 to 47
        g.air.push([0.0, 0.0, 0.0, 0.0, 9.0])
    end for
    g.airNext = 0
    g.bars = []
    for i = 0 to 59
        g.bars.push(0)
    end for
    g.barAt = 0
    ' the text rows in the panel on the right
    g.rows = CreateObject("roBitmap", { width: 268, height: 270, alphaEnable: false })
    g.rows.Clear(0)
    g.want = []
    g.have = []
    for i = 0 to 14
        g.want.push(["", 0])
        g.have.push("")
    end for
    g.rowNext = 0
    info = CreateObject("roDeviceInfo")
    g.model = info.GetModelDisplayName()
    LiveClockReady(g)
end sub

' The music video: small pictures, 195 on a sheet. They come from our server while the show runs, one sheet
' after the other. The Roku loads and unpacks them beside the drawing.
sub LiveAskFilm(g as Object, k as Integer)
    if g.textures = invalid
        g.textures = CreateObject("roTextureManager")
        g.textures.SetMessagePort(g.port)
    end if
    ask = CreateObject("roTextureRequest", g.filmUrl + k.ToStr() + ".jpg")
    ask.SetCertificatesFile("common:/certs/ca-bundle.crt")
    ask.InitClientCertificates()
    g.filmAsks[ask.GetId().ToStr()] = { sheet: k, clock: CreateObject("roTimespan") }
    g.textures.RequestTexture(ask)
end sub

sub LiveFilmCame(g as Object, e as Object)
    id = e.GetId().ToStr()
    ask = g.filmAsks[id]
    if ask = invalid or e.GetState() < 3 then return
    g.filmAsks.Delete(id)
    sheets = (g.song.shots - 1) \ 195 + 1
    name = (ask.sheet + 1).ToStr() + " of " + sheets.ToStr()
    sheet = invalid
    if e.GetState() = 3 then sheet = e.GetBitmap()
    if sheet = invalid or sheet.GetWidth() < 1950
        g.filmTries = g.filmTries + 1
        LiveLog(g, "< no pictures " + name, 4)
        if g.filmTries < 4 then LiveAskFilm(g, ask.sheet)
        return
    end if
    LiveLog(g, "< pictures " + name + ": " + ask.clock.TotalMilliseconds().ToStr() + " ms", 2)
    g.sheets.push(sheet)
    for i = 0 to 194
        if g.film.count() < g.song.shots then g.film.push(CreateObject("roRegion", sheet, (i mod 15) * 130, (i \ 15) * 74, 130, 74))
    end for
    if ask.sheet + 1 < sheets then LiveAskFilm(g, ask.sheet + 1)
end sub

' One small picture for each letter.
function LiveLetters(file as String, w as Integer, h as Integer) as Object
    sheet = CreateObject("roBitmap", file)
    all = []
    for i = 0 to 95
        all.push(CreateObject("roRegion", sheet, (i mod 16) * w, (i \ 16) * h, w, h))
    end for
    return all
end function

' The code panel, the falling code, and the page of code with letter-shaped holes.
sub LiveMakeCode(g as Object)
    tint = [&hC8D2C8FF, &hE070E0FF, &h24D4E6FF, &hEBE61EFF, &h6E9678FF]
    g.pages = {}
    all = ""
    for each name in ["answer", "pong", "test", "picture", "words"]
        lines = g.code.parts[name].lines
        kinds = g.code.parts[name].kinds
        page = CreateObject("roBitmap", { width: 384, height: LiveMax(23, lines.count()) * 18, alphaEnable: false })
        page.Clear(0)
        for n = 0 to lines.count() - 1
            line = lines[n]
            for i = 0 to Len(line) - 1
                c = Asc(Mid(line, i + 1, 1)) - 32
                if c > 0 and c < 95 then page.DrawObject(4 + i * 9, n * 18, g.small[c], tint[Val(Mid(kinds[n], i + 1, 1), 10)])
            end for
            if Len(line) > 0 then all = all + line.Trim() + " "
        end for
        page.Finish()
        g.pages[name] = page
    end for
    long = Len(all)
    sheet = CreateObject("roBitmap", { width: 192, height: 384, alphaEnable: false })
    sheet.Clear(0)
    g.strips = []
    for k = 0 to 15
        for i = 0 to 15
            c = Asc(Mid(all, (k * 131 + i) mod long + 1, 1)) - 32
            shine = Int(255 * ((i + 1) / 16) ^ 1.2)
            tone = &h50D25A00 + shine
            if i = 15 then tone = &hDCEBDCFF
            sheet.DrawObject(k * 12, i * 24, g.letters[c], tone)
        end for
        g.strips.push(CreateObject("roRegion", sheet, k * 12, 0, 12, 384))
    end for
    sheet.Finish()
    g.fallY = []
    g.fall = []
    for i = 0 to 534
        g.fallY.push(-384.0 + Rnd(1100))
        g.fall.push(110.0 + Rnd(190))
    end for
    holes = LiveLetters("pkg:/images/live/holes.png", 10, 16)
    wall = CreateObject("roBitmap", { width: 1290, height: 720, alphaEnable: false })
    k = 0
    g.wall = []
    g.run = []
    for r = 0 to 44
        for i = 0 to 128
            c = Asc(Mid(all, k mod long + 1, 1)) - 32
            k = k + 1
            if c = 0 or c > 94
                c = Asc(Mid(all, k mod long + 1, 1)) - 32
                k = k + 1
            end if
            wall.DrawObject(i * 10, r * 16, holes[c])
        end for
        g.wall.push(CreateObject("roRegion", wall, 0, r * 16, 1290, 16))
        g.run.push(4.0 + ((r * 37) mod 29) * 0.3)      ' faster rows flicker where the film is bright
    end for
    wall.Finish()
end sub

' The song's words, each one a small picture. The Roku's own font draws them.
sub LiveMakeWords(g as Object)
    fonts = CreateObject("roFontRegistry")
    font = fonts.GetDefaultFont(46, true, false)
    big = fonts.GetDefaultFont(148, true, false)
    mid1 = fonts.GetDefaultFont(28, true, false)
    high = font.GetOneLineHeight()
    space = font.GetOneLineWidth(" ", 200)
    sheet = invalid
    x = 0
    y = 0
    g.words = []
    for each line in g.song.lines
        out = { at: line.at, words: [], text: "" }
        wide = -space
        for each w in line.words
            wide = wide + space + font.GetOneLineWidth(w[1], 1000)
        end for
        left = (1280 - wide) \ 2
        for each w in line.words
            size = font.GetOneLineWidth(w[1], 1000)
            if x + size > 1020
                x = 0
                y = y + high + 2
            end if
            if sheet = invalid or y + high > 1024
                sheet = CreateObject("roBitmap", { width: 1024, height: 1024, alphaEnable: true })
                sheet.Clear(&hFFFFFF00)
                x = 0
                y = 0
            end if
            sheet.DrawText(w[1], x, y, &hFFFFFFFF, font)
            out.words.push({ at: w[0], x: left, w: size, pic: CreateObject("roRegion", sheet, x, y, size, high) })
            out.text = out.text + w[1] + " "
            x = x + size + 3
            left = left + size + space
        end for
        out.text = out.text.Trim()
        g.words.push(out)
    end for
    g.big = {}
    for each txt in ["WE LIKE YOU!", "YES, EVEN YOU!", "CHANNEL 62½!"]
        g.big[txt] = LiveText(txt, big)
    end for
    g.title = []
    for each txt in g.titles
        g.title.push(LiveText(tr(txt), mid1))
    end for
    g.said = {}
    for each txt in ["GOOD DOG!", "YES!", "a little early", "a little late", "62 misses!", "½ misses!", "Up and down move your paddle. OK on the beat!", "Paused"]
        g.said[txt] = LiveText(tr(txt), mid1)
    end for
    g.mid1 = mid1
end sub

function LiveText(txt as String, font as Object) as Object
    w = font.GetOneLineWidth(txt, 1280)
    h = font.GetOneLineHeight()
    b = CreateObject("roBitmap", { width: w + 2, height: h, alphaEnable: true })
    b.Clear(&hFFFFFF00)
    b.DrawText(txt, 0, 0, &hFFFFFFFF, font)
    b.Finish()
    return b
end function

sub LiveWait(g as Object, txt as String)
    font = CreateObject("roFontRegistry").GetDefaultFont(34, true, false)
    w = font.GetOneLineWidth(txt, 1280)
    for i = 1 to 2
        g.screen.Clear(&h161616FF)
        g.screen.DrawText(txt, (1280 - w) \ 2, 336, &hEBE61EFF, font)
        g.screen.SwapBuffers()
    end for
end sub

sub LiveStart(g as Object)
    if not g.on then return
    g.t = -1.0
    if g.o.from <> invalid then g.t = g.o.from
    g.base = 0.0
    if g.o.capture = invalid
        g.player.Play()
    else
        while g.film.count() < g.song.shots and g.filmTries < 4
            LiveListen(g)
        end while
        g.playing = true
    end if
    g.whole.Mark()
end sub

' ---------------------------------------------------------------- one picture
sub LiveFrame(g as Object)
    g.work1.Mark()
    g.shown = g.n
    g.n = 0
    LiveTick(g)
    s = g.s
    if g.ended or g.look < 3 or g.look = 4 or not g.hasFilm then s.Clear(&h161616FF)
    if g.ended
        LiveReport(g)
    else
        k = g.look
        more = g.extra
        if k = 0 then LiveRain(g, more)
        if k = 1
            LiveRain(g, more * 2 \ 3)
            LiveCrowd(g, LiveMin(170, more \ 3))
        end if
        if k = 2 then LiveTest(g)
        if (k = 3 or k >= 5) and g.hasFilm then LivePicture(g)
        if k > 5 and not g.hasFilm then LiveRain(g, more \ 2)
        if k = 3 or k = 5 then LiveSnow(g, LiveMin(26, more))
        if k = 4
            LiveRain(g, 0)
            LiveCrowd(g, LiveMin(544, more))
        end if
        if k = 6 then LiveCrowd(g, LiveMin(238, more))
        if k = 7
            LiveSnow(g, LiveMin(140, more \ 4))
            LiveCrowd(g, LiveMin(544, more * 3 \ 4))
        end if
        if k = 0 then LiveCalls(g)
        if k = 1 or k = 6 then LivePong(g)
        if k = 4 or k = 7 then LiveWords(g)
        LivePanels(g)
        LiveSing(g)
        LiveTop(g)
        LiveAir(g)
        LiveSay(g)
    end if
    ms = g.work1.TotalMilliseconds()
    LiveFlip(g)
    all = g.whole.TotalMilliseconds()
    g.whole.Mark()
    LiveCount(g, ms, all)
end sub

' Shows the picture. The screen waits for the TV here, up to a 60th of a second.
sub LiveFlip(g as Object)
    if g.o.capture = invalid
        g.screen.SwapBuffers()
    else
        g.o.showPicture(g)
    end if
end sub

sub LiveCount(g as Object, ms as Integer, all as Integer)
    if g.t < 0 or g.ended or g.paused then return
    g.frames = g.frames + 1
    g.workSum = g.workSum + ms
    g.work = g.work * 0.9 + ms * 0.1
    if ms > g.worst then g.worst = ms
    if g.n > g.most then g.most = g.n
    g.bars[g.barAt] = all
    g.barAt = (g.barAt + 1) mod 60
    g.lag = g.lag * 0.95
    if g.o.capture <> invalid then all = 16
    if all > 25
        g.late = g.late + 1
        g.lag = g.lag + 1
        g.sceneLate = g.sceneLate + 1
    end if
    g.sceneFrames = g.sceneFrames + 1
    if ms > g.sceneWorst then g.sceneWorst = ms
    g.sceneSum = g.sceneSum + ms
end sub

' The song's clock, the beat, and which part of the show this is.
sub LiveTick(g as Object)
    old = g.t
    if g.o.capture <> invalid
        g.t = g.t + g.o.capture
    else if g.playing and not g.paused
        g.t = g.base + g.clock.TotalMilliseconds() / 1000.0
    end if
    g.dt = g.t - old
    if g.dt < 0 or g.dt > 0.2 then g.dt = 0.016
    if g.paused then g.dt = 0.0
    beats = g.song.beats
    last = beats.count() - 1
    while g.b < last and g.t >= beats[g.b + 1]
        g.b = g.b + 1
        if g.b mod 8 = 0 and g.scene > 0 then LiveAsk(g, (g.b \ 8) mod 2)
    end while
    if g.b >= 0 and g.b < last
        g.p = (g.t - beats[g.b]) / (beats[g.b + 1] - beats[g.b])
        g.kick = (1.0 - g.p) * (1.0 - g.p)
    else
        g.p = 0.0
        g.kick = 0.0
    end if
    k = 0
    while k < 7 and g.t >= g.starts[k + 1]
        k = k + 1
    end while
    if k <> g.scene then LiveScene(g, k)
    if g.t > g.song.length and not g.ended
        g.ended = true
        LiveStats(g)
        print "LIVE done on "; g.model; ": "; g.frames; " pictures, late "; g.late; ", limit "; g.limit; ", most things "; g.most; ", most extra "; g.mostExtra; ", code ms "; g.workSum / g.frames; ", worst "; g.worst; ", clock "; g.clockOff
        for each x in g.stats
            print "LIVE  part "; x.scene; ": "; x.frames; " pictures, late "; x.late; ", code ms "; x.mean; ", worst "; x.worst
        end for
    end if
    if g.scene = 0
        while g.nextCall < 3 and g.t > 0.9 + g.nextCall * 1.6
            if g.nextCall < 2
                LiveAsk(g, g.nextCall)
            else
                LiveAskClock(g)
            end if
            g.nextCall = g.nextCall + 1
        end while
    end if
    LivePower(g)
    LiveNumbers(g)
end sub

sub LiveScene(g as Object, k as Integer)
    LiveStats(g)
    g.scene = k
    g.sceneAt = g.t
    ' without the film, Pong takes its place
    g.hasFilm = (g.film.count() = g.song.shots)
    g.look = k
    if (k = 3 or k = 5) and not g.hasFilm then g.look = 1
    g.codeY = 0.0
    g.lastRan = invalid
    g.extra = LiveMin(g.extra, 100)
    g.hitB = -1
    g.shout = invalid
    if k = 2
        g.many = 40
        g.limit = 0
        g.testB = g.b
        g.lag = 0.0
    end if
    if k = 1 then LiveNote(g, "Up and down move your paddle. OK on the beat!")
end sub

sub LiveStats(g as Object)
    if g.scene >= 0 and g.sceneFrames > 0 then g.stats.push({ scene: g.scene, frames: g.sceneFrames, late: g.sceneLate, worst: g.sceneWorst, mean: g.sceneSum / g.sceneFrames })
    g.sceneFrames = 0
    g.sceneLate = 0
    g.sceneWorst = 0
    g.sceneSum = 0
end sub

' ---------------------------------------------------------------- what the screen shows
' Every Roku gets as much as it can draw in time. Four times a second: is there time left, or are pictures late?
sub LivePower(g as Object)
    if g.t - g.powerAt < 0.25 and g.t >= g.powerAt then return
    g.powerAt = g.t
    if g.work < 10.0 and g.lag < 0.45
        g.extra = LiveMin(1200, g.extra + 25 + g.extra \ 8)
    else if g.work > 12.5 or g.lag > 1.1
        g.extra = g.extra * 4 \ 5
    end if
    if g.extra > g.mostExtra then g.mostExtra = g.extra
end sub

' Falling code: one column of letters across the screen, and as many more as there is time for.
sub LiveRain(g as Object, more as Integer)
    s = g.s
    y = g.fallY
    v = g.fall
    strips = g.strips
    dt = g.dt
    last = 106 + LiveMin(428, more)
    for i = last to 0 step -1
        k = i \ 107
        a = y[i] + v[i] * dt * (1.0 - 0.16 * k)
        if a > 720 then a = -384.0
        y[i] = a
        s.DrawObject((i mod 107) * 12, a, strips[(i * 5) mod 16], &hFFFFFF00 + 215 - 42 * k)
    end for
    g.n = g.n + last + 1
end sub

' A crowd of marigolds. Rows further back are higher up, smaller and darker. Everybody jumps on the beat.
sub LiveCrowd(g as Object, many as Integer)
    s = g.s
    sn = g.sn
    jump = 8 * g.sn[Int(g.p * 512) and 1023]
    wave = Int(g.t * 300)
    turn = Int(g.t * 3)
    for i = many - 1 to 0 step -1
        row = i \ 34
        col = i mod 34
        hop = 6 * sn[(col * 61 + row * 170 + wave) and 1023]
        if (col + row + g.b) mod 2 = 0 then hop = hop + jump
        x = col * 40 - 40 + (row mod 2) * 20
        if row < 5
            s.DrawObject(x, 676 - row * 25 - hop, g.f40[(turn + i) and 7], &hFFFFFFFF - (row * &h16161600))
        else
            s.DrawObject(x + 8, 690 - row * 25 - hop, g.f24[(turn + i) and 7], &h969696FF)
        end if
    end for
    g.n = g.n + many
end sub

' Marigolds falling gently over everything.
sub LiveSnow(g as Object, many as Integer)
    s = g.s
    sn = g.sn
    t = g.t * 60
    turn = Int(g.t * 9)
    for i = 0 to many - 1
        place = g.spread[i]
        down = t * (1.0 + (i and 7) * 0.22) + place[1]
        x = place[0] + 26 * sn[(i * 90 + Int(t * 4)) and 1023]
        s.DrawObject(x - 20, Int(down) mod 760 - 36, g.f24[(turn + i) and 7])
    end for
    g.n = g.n + many
end sub

'@show answer
' A server answered. Runs at that moment.
sub LiveAnswer(g, e)
    c = g.calls[e.GetSourceIdentity().ToStr()]
    if c = invalid then return
    ms = c.clock.TotalMilliseconds()
    code = e.GetResponseCode()
    if code = 200 : LiveRan(g, 1)
        size = LiveSize(c.file)
        LiveLog(g, "< 200 OK " + ms.ToStr() + " ms" + size, 2) : LiveRan(g, 2)
        if g.best = 0 or ms < g.best
            g.best = ms : LiveRan(g, 3)
        end if
    else
        LiveLog(g, "< no answer " + code.ToStr(), 4) : LiveRan(g, 4)
        ms = -1
    end if
    LiveLand(g, c.to, ms)
    g.calls.Delete(c.id)
end sub
'@end

'@show pong
' Pong. The song decides when the ball hits.
sub LivePong(g)
    k = 2
    if g.scene = 6 then k = 1
    b = g.b - g.b mod k
    q = (g.b - b + g.p) / k
    left = (b \ k) mod 2 = 0
    y0 = g.song.spots[(b \ k) mod 64]
    y1 = g.song.spots[(b \ k + 1) mod 64]
    if g.hitB <> b
        g.hitB = b
        LiveHit(g, left, y0) : LiveRan(g, 10)
    end if
    x = 500 + 280 * q
    if not left then x = 780 - 280 * q
    y = y0 + (y1 - y0) * q
    LivePaddles(g, left, y0, y1, q)
    LiveBall(g, x, y) : LiveRan(g, 11)
end sub

sub LiveHit(g, left, y)
    if left and Abs(g.padL - y) > 62
        g.you = g.you + 1 : LiveRan(g, 12)
        LiveNote(g, "62 misses!")
    else if not left and g.b mod 7 = 3
        g.me = g.me + 1 : LiveRan(g, 13)
        LiveNote(g, "½ misses!")
    else
        LiveBurst(g, LiveSide(left), y, 4) : LiveRan(g, 14)
    end if
end sub
'@end

function LiveSide(left as Boolean) as Integer
    if left then return 490
    return 790
end function

sub LivePaddles(g as Object, left as Boolean, y0 as Float, y1 as Float, q as Float)
    s = g.s
    s.DrawRect(464, 96, 352, 420, &h161616B0)
    for i = 0 to 9
        s.DrawRect(637, 104 + i * 42, 6, 22, &hEBEBEB60)
    end for
    ' yours: it plays by itself until you press up or down
    if g.byHand > 0
        g.byHand = g.byHand - g.dt
        if g.up then g.padL = g.padL - 620 * g.dt
        if g.down then g.padL = g.padL + 620 * g.dt
    else
        goal = y0
        if not left then goal = y1
        if left and q > 0.35 then goal = 300
        g.padL = g.padL + (goal - g.padL) * LiveMin(1.0, g.dt * 11)
    end if
    if g.padL < 150 then g.padL = 150
    if g.padL > 460 then g.padL = 460
    goal = y1
    if not left then goal = y0
    if not left and q > 0.35 then goal = 300
    g.padR = g.padR + (goal - g.padR) * LiveMin(1.0, g.dt * 11)
    s.DrawRect(472, g.padL - 52, 14, 104, &hEBE61EFF)
    s.DrawRect(794, g.padR - 52, 14, 104, &hE040E0FF)
    LiveDigits(g, g.me.ToStr(), 566, 108, &hEBE61EFF)
    LiveDigits(g, g.you.ToStr(), 680, 108, &hE040E0FF)
    g.n = g.n + 14
end sub

sub LiveBall(g as Object, x as Float, y as Float)
    if g.trail = invalid then g.trail = []
    g.trail.unshift([x, y])
    if g.trail.count() > 9 then g.trail.pop()
    for i = g.trail.count() - 1 to 2 step -3
        g.s.DrawObject(g.trail[i][0] - 20, g.trail[i][1] - 20, g.f40[0], &hFFFFFF00 + 150 - i * 13)
    end for
    g.s.DrawObject(x - 36, y - 36, g.f72[Int(g.t * 24) mod 8])
    g.n = g.n + 4
end sub

'@show test
' How much can this Roku draw?
' More on every beat, until it is late.
sub LiveTest(g)
    if g.b > g.testB and g.limit = 0
        g.testB = g.b
        if g.lag < 2 and g.many < 1600
            g.many = g.many + 24 + g.many \ 7 : LiveRan(g, 20)
        else
            g.many = g.many - g.many \ 6 : LiveRan(g, 21)
            g.limit = g.many
        end if
    end if
    g.turn = g.turn + g.dt * 11
    turn = Int(g.turn)
    w = Int(g.t * 7)
    for i = 0 to g.many - 1
        a = (i * 61 + turn * (2 + i mod 3)) and 1023
        r = g.rad[i and 255]
        x = 628 + g.cs[a] * r * 1.15
        y = 296 + g.sn[a] * r * 0.62
        g.s.DrawObject(x, y, g.f24[(i + w) and 7])
    end for
    g.n = g.n + g.many : LiveRan(g, 22)
end sub
'@end

'@show picture
' A small picture, made huge, behind a wall
' of code. The letters are holes in the wall.
sub LivePicture(g)
    c = g.song.cuts[g.cut]
    while g.t >= c.to and g.cut < 6
        g.cut = g.cut + 1 : LiveRan(g, 30)
        c = g.song.cuts[g.cut]
    end while
    k = c.first + LiveMax(0, g.t - c.at) * g.song.fps
    n = Int(k)
    if n > c.first + c.n - 2 then n = c.first + c.n - 2
    z = 10.0 + 0.2 * g.kick
    x = 640 - 65 * z
    y = 360 - 37 * z
    g.s.SetAlphaEnable(false)
    g.s.DrawScaledObject(x, y, z, z, g.film[n])
    g.s.SetAlphaEnable(true)
    mix = &hFFFFFF00 + Int((k - n) * 255)
    g.s.DrawScaledObject(x, y, z, z, g.film[n + 1], mix) : LiveRan(g, 31)
    for r = 0 to 44
        o = Int(g.t * g.run[r]) + r * 197
        o = o mod 1290
        g.s.DrawObject(-o, r * 16, g.wall[r])
        g.s.DrawObject(1290 - o, r * 16, g.wall[r])
    end for
    g.n = g.n + 92
end sub
'@end

'@show words
' Everybody sings.
sub LiveWords(g)
    i = g.line
    now = g.words[i]
    if now.at <> g.wordsB and now.at <= g.t
        g.fresh = (g.shout = invalid or g.t - g.wordsB > 3)
        g.wordsB = now.at
        g.shout = LiveShout(now.text) : LiveRan(g, 40)
        LiveBurst(g, 200 + Rnd(880), 250, 8) : LiveRan(g, 41)
    end if
    if g.shout = invalid then return
    pic = g.big[g.shout]
    a = LiveMin(1, (g.t - g.wordsB) * 6)
    z = 1.05 - 0.05 * a + 0.012 * g.kick
    x = 640 - pic.GetWidth() * z / 2
    y = 270 - pic.GetHeight() * z / 2
    c = g.color[i mod 7]
    if g.fresh then c = c - 255 + Int(255 * a)
    g.s.DrawScaledObject(x + 5, y + 6, z, z, pic, &h161616C0)
    g.s.DrawScaledObject(x, y, z, z, pic, c) : LiveRan(g, 42)
end sub
'@end

function LiveShout(txt as String) as Dynamic
    if Instr(1, txt, "EVEN YOU") > 0 then return "YES, EVEN YOU!"
    if Instr(1, UCase(txt), "SIXTY-TWO") > 0 then return "CHANNEL 62½!"
    if Instr(1, txt, "LIKE YOU") > 0 then return "WE LIKE YOU!"
    return invalid
end function

' The song's words. A marigold hops from one to the next.
sub LiveSing(g as Object)
    t = g.t
    last = g.words.count() - 1
    while g.line < last and t >= g.words[g.line + 1].at - 0.3
        g.line = g.line + 1
    end while
    now = g.words[g.line]
    list = now.words
    done = list[list.count() - 1].at + 1.6
    if g.scene = 4 or t < now.at - 1.2 or t > done then return
    s = g.s
    s.DrawRect(0, 566, 1280, 88, &h161616C8)
    ball = -1
    for i = 0 to list.count() - 1
        w = list[i]
        tone = &hB4B4B4FF
        if t >= w.at
            ball = i
            tone = &hEBE61EFF
            if t < w.at + 0.12 then tone = &hEBEBEBFF
        end if
        s.DrawObject(w.x, 584, w.pic, tone)
    end for
    if ball < 0
        q = LiveMax(0, 1 - (now.at - t) / 0.3)
        x = list[0].x + list[0].w / 2
        y = 556 - 80 * (1 - q)
    else
        w = list[ball]
        x = w.x + w.w / 2
        y = 556
        if ball < list.count() - 1
            v = list[ball + 1]
            q = (t - w.at) / LiveMax(0.05, v.at - w.at)
            x = x + (v.x + v.w / 2 - x) * q
            y = 556 - LiveMin(46, 150 * (v.at - w.at)) * 4 * q * (1 - q)
        else
            y = 556 - 26 * 4 * g.p * (1 - g.p)
        end if
    end if
    s.DrawObject(x - 20, y - 20, g.f40[Int(t * 14) mod 8])
    g.n = g.n + list.count() + 2
end sub

' Flowers in the air: x, y, speed across, speed down, age.
sub LiveBurst(g as Object, x as Float, y as Float, many as Integer)
    for i = 1 to many
        a = Rnd(1024) - 1
        v = 90 + Rnd(260)
        f = g.air[g.airNext]
        f[0] = x
        f[1] = y
        f[2] = g.cs[a] * v
        f[3] = g.sn[a] * v - 160
        f[4] = 0.0
        g.airNext = (g.airNext + 1) mod 48
    end for
end sub

sub LiveAir(g as Object)
    dt = g.dt
    for each f in g.air
        if f[4] < 1.5
            f[4] = f[4] + dt
            f[3] = f[3] + 620 * dt
            f[0] = f[0] + f[2] * dt
            f[1] = f[1] + f[3] * dt
            g.s.DrawObject(f[0] - 20, f[1] - 20, g.f40[Int(f[4] * 20) mod 8])
            g.n = g.n + 1
        end if
    end for
end sub

' Each question to a server flies out as a marigold, and comes home when the answer is really there.
sub LiveCalls(g as Object)
    s = g.s
    names = ["channel list", "video server", "atomic clock"]
    s.DrawRect(470, 250, 100, 84, &h161616E0)
    s.DrawRect(470, 250, 100, 4, &hEBE61EFF)
    LiveLine(g, s, "this Roku", 480, 284, &hEBE61EFF)
    for i = 0 to 2
        y = 160 + i * 120
        s.DrawLine(570, 292, 800, y + 22, &hEBEBEB50)
        s.DrawRect(800, y - 6, 126, 56, &h161616E0)
        tone = &h787878FF
        f = g.flight[i]
        if f <> invalid
            tone = &h24D4E6FF
            q = LiveMin(1.0, (g.t - f.out) * 2.2)
            if f.home <> invalid
                tone = &h30D940FF
                if f.ms = "no answer" then tone = &hE64B3CFF
                q = 1.0 - LiveMin(1.0, (g.t - LiveMax(f.home, f.out + 0.46)) * 2.2)
                if q > 1 then q = LiveMin(1.0, (g.t - f.out) * 2.2)
                LiveLine(g, s, f.ms, 814, y + 24, tone)
            end if
            x = 570 + 230 * q
            if q > 0 then s.DrawObject(x - 20, 272 + (y - 270) * q, g.f40[Int(g.t * 20) mod 8])
        end if
        s.DrawRect(800, y - 6, 126, 4, tone)
        LiveLine(g, s, names[i], 809, y + 4, tone)
    end for
    g.n = g.n + 14
end sub

sub LiveLand(g as Object, i as Integer, ms as Integer)
    f = g.flight[i]
    if f = invalid then return
    f.home = g.t
    f.ms = ms.ToStr() + " ms"
    if ms < 0 then f.ms = "no answer"
    if g.scene = 0 then LiveBurst(g, 550, 292, 3)
end sub

' ---------------------------------------------------------------- the panels
sub LivePanels(g as Object)
    ' both slide away while the whole screen sings
    goal = 0.0
    if g.scene = 4 then goal = 1.0
    if g.scene = 7 then goal = 1.0
    if g.look = 3 and g.t - g.sceneAt > 4.4 then goal = 1.0
    if g.look = 5 and g.t - g.sceneAt < 5.4 then goal = 1.0
    ' coming back, they start close to their place: letters that slide across a bright picture flicker
    if goal = 0 and g.slide > 0.12 then g.slide = 0.12
    g.slide = g.slide + (goal - g.slide) * LiveMin(1.0, g.dt * 7)
    if g.slide > 0.985 then return
    off = Int(g.slide * 460)
    s = g.s
    s.DrawRect(64 - off, 96, 384, 420, &h161616D8)
    ' the code that is running now
    part = g.parts[g.look]
    page = g.pages[part]
    line = 0
    if g.lastRan <> invalid and g.code.marks[g.lastRan][0] = part then line = g.code.marks[g.lastRan][1] - 12
    goal = LiveMax(0, LiveMin(line * 18, page.GetHeight() - 414))
    g.codeY = g.codeY + (goal - g.codeY) * LiveMin(1.0, g.dt * 5)
    top = Int(g.codeY + 0.5)
    for each id in g.ran
        at = g.code.marks[id]
        age = g.t - g.heat[id]
        y = at[1] * 18 - top
        if at[0] = part and age >= 0 and age < 0.5 and y >= 0 and y <= 396
            s.DrawRect(64 - off, 99 + y, 384, 18, &h2F7D3C00 + Int(255 * (1 - age * 2)))
            g.n = g.n + 1
        end if
    end for
    s.DrawObject(64 - off, 99, CreateObject("roRegion", page, 0, top, 384, 414))
    ' what is measured now
    x = 948 + off
    s.DrawRect(x - 10, 96, 288, 420, &h161616D8)
    LiveDigits(g, g.fpsText, x, 100, g.fpsTone)
    s.DrawRect(x, 166 + 33, 240, 1, &hEBEBEB50)
    bars = g.bars
    at = g.barAt
    for i = 0 to 59
        h = bars[(at + i) mod 60]
        tone = &h30D940FF
        if h > 25 then tone = &hE64B3CFF
        if h > 50 then h = 50
        s.DrawRect(x + i * 4, 216 - h, 3, h, tone)
    end for
    LiveRows(g)
    s.DrawObject(x, 224, g.rows)
    g.n = g.n + 68
end sub

' The rows of text on the right. One row at most is written again for each picture.
sub LiveRows(g as Object)
    for k = 1 to 15
        i = g.rowNext
        g.rowNext = (g.rowNext + 1) mod 15
        txt = g.want[i][0]
        if txt <> g.have[i]
            g.have[i] = txt
            g.rows.DrawRect(0, i * 18, 268, 18, 0)
            LiveLine(g, g.rows, txt, 0, i * 18, g.want[i][1])
            return
        end if
    end for
end sub

sub LiveLine(g as Object, s as Object, txt as String, x as Integer, y as Integer, tone as Integer)
    small = g.small
    for i = 1 to Len(txt)
        c = Asc(Mid(txt, i, 1)) - 32
        if c > 0 and c < 95 then s.DrawObject(x + (i - 1) * 9, y, small[c], tone)
    end for
end sub

sub LiveNumbers(g as Object)
    if g.numbersAt <> invalid and g.t - g.numbersAt < 0.25 and g.t >= g.numbersAt then return
    g.numbersAt = g.t
    sum = 0
    for each ms in g.bars
        sum = sum + ms
    end for
    fps = 0.0
    if sum > 0 then fps = LiveMin(60.0, 60000.0 / sum)
    g.fpsText = Str(Int(fps * 10 + 0.5) / 10).Trim()
    if Instr(1, g.fpsText, ".") = 0 then g.fpsText = g.fpsText + ".0"
    g.fpsTone = &h30D940FF
    if fps < 50 then g.fpsTone = &hE64B3CFF
    if g.frames mod 60 < 16 then g.memory = g.monitor.GetChannelAvailableMemory() \ 1024
    white = &hD2D2D2FF
    g.want[0] = ["pictures a second", white]
    g.want[1] = ["my code  " + Str(Int(g.work * 10) / 10).Trim() + " ms a picture", white]
    g.want[2] = ["drawing  " + g.shown.ToStr() + " things", white]
    if g.scene = 2
        g.want[2] = ["marigolds  " + g.many.ToStr(), &hEBE61EFF]
        if g.limit > 0 then g.want[2] = ["my limit: " + g.limit.ToStr() + " marigolds", &hEBE61EFF]
    end if
    g.want[3] = ["memory   " + g.memory.ToStr() + " MB free", white]
    g.want[4] = ["song     " + Str(Int(LiveMax(0, g.t) * 10) / 10).Trim() + " s, beat " + LiveMax(0, g.b).ToStr(), white]
    g.want[5] = ["", 0]
    g.want[6] = ["talking to", &h24D4E6FF]
    first = LiveMax(0, g.logs.count() - 8)
    for i = 0 to 7
        if first + i < g.logs.count() then g.want[7 + i] = g.logs[first + i]
    end for
end sub

sub LiveTop(g as Object)
    s = g.s
    s.DrawRect(0, 0, 1280, 88, &h161616C0)
    s.DrawObject(64, 34, g.logo)
    if g.slide > 0.5 then LiveLine(g, s, g.fpsText + " pictures a second, " + g.shown.ToStr() + " things, drawn live", 190, 50, &h30D940FF)
    pic = g.title[g.look]
    a = LiveMin(1, (g.t - g.sceneAt) * 3)
    if g.t < 0 then a = 1
    s.DrawObject(1216 - pic.GetWidth(), 42, pic, &h24D4E600 + Int(255 * LiveMax(0, a)))
    g.n = g.n + 3
end sub

sub LiveDigits(g as Object, txt as String, x as Integer, y as Integer, tone as Integer)
    for i = 1 to Len(txt)
        c = Mid(txt, i, 1)
        k = Asc(c) - 48
        if c = "." then k = 10
        if c = "-" then k = 11
        if k >= 0 and k < 12 then g.s.DrawObject(x + (i - 1) * 34, y, g.digits[k], tone)
    end for
    g.n = g.n + Len(txt)
end sub

sub LiveNote(g as Object, txt as String, more = "" as String)
    g.msg = txt
    g.more = more
    g.msgAt = g.t
end sub

sub LiveSay(g as Object)
    if g.paused then LiveNote(g, "Paused")
    if g.msg = invalid then return
    age = g.t - g.msgAt
    if age > 4 or (age > 1.3 and Len(g.msg) < 20) then return
    pic = g.said[g.msg]
    w = pic.GetWidth() + Len(g.more) * 12
    x = 640 - w \ 2
    g.s.DrawRect(x - 14, 526, w + 28, 38, &h161616D8)
    g.s.DrawObject(x, 528, pic, &h30D940FF)
    for i = 1 to Len(g.more)
        g.s.DrawObject(x + pic.GetWidth() + (i - 1) * 12, 532, g.letters[Asc(Mid(g.more, i, 1)) - 32], &hEBEBEBFF)
    end for
end sub

sub LiveRan(g as Object, id as Integer)
    k = id.ToStr()
    if g.heat[k] = invalid then g.ran.push(k)
    g.heat[k] = g.t
    if id <> 11 and id <> 22 and id <> 31 and id <> 42 then g.lastRan = k
end sub

' ---------------------------------------------------------------- the remote, the player and the servers
sub LiveListen(g as Object)
    e = g.port.GetMessage()
    while e <> invalid
        k = type(e)
        if k = "roUniversalControlEvent"
            LiveKey(g, e.GetInt())
        else if k = "roAudioPlayerEvent"
            LivePlayer(g, e)
        else if k = "roUrlEvent"
            LiveAnswer(g, e)
        else if k = "roSocketEvent"
            LiveClock(g)
        else if k = "roTextureRequestEvent"
            LiveFilmCame(g, e)
        end if
        e = g.port.GetMessage()
    end while
    if g.o.channelPort <> invalid
        e = g.o.channelPort.GetMessage()
        while e <> invalid
            g.held.push(e)
            if type(e) = "roInputEvent" or type(e) = "roSGScreenEvent" then g.on = false
            e = g.o.channelPort.GetMessage()
        end while
    end if
    if g.askSpan <> invalid then LiveClock(g)
    if g.waking <> invalid and g.waking.TotalMilliseconds() > 700 then LiveWake(g)
    if g.o.eachPicture <> invalid then g.o.eachPicture(g)
end sub

sub LivePlayer(g as Object, e as Object)
    if e.isStatusMessage() and e.GetMessage() = "start of play"
        g.clock.Mark()
        g.playing = true
    else if e.isResumed()
        LiveWake(g)
    else if e.isRequestFailed()
        ' no sound: the show goes on by the Roku's own clock
        if not g.playing
            g.clock.Mark()
            g.playing = true
        end if
        g.noSound = true
    else if e.isFullResult()
        print "LIVE the song ended at "; g.base + g.clock.TotalMilliseconds() / 1000.0
    end if
end sub

sub LiveWake(g as Object)
    if not g.paused then return
    g.base = g.t
    g.clock.Mark()
    g.paused = false
    g.waking = invalid
    g.msg = invalid
end sub

sub LiveKey(g as Object, k as Integer)
    if k = 0
        g.on = false
    else if g.ended
        if k = 6 then LiveAgain(g)
    else if k = 6
        LiveTap(g)
    else if k = 13
        if g.paused
            ' the clock runs again when the player says that the sound does
            g.player.Resume()
            g.waking = CreateObject("roTimespan")
        else if g.playing
            g.player.Pause()
            g.paused = true
            g.waking = invalid
        end if
    else if k = 2 or k = 3
        g.up = (k = 2)
        g.down = (k = 3)
        g.byHand = 4.0
    else if k = 102
        g.up = false
    else if k = 103
        g.down = false
    end if
end sub

sub LiveAgain(g as Object)
    g.ended = false
    g.player.Stop()
    g.append({ t: -1.0, b: -1, base: 0.0, playing: false, line: 0, cut: 0, scene: -1, frames: 0, late: 0, workSum: 0.0, most: 0, taps: 0, good: 0, offs: [], me: 0, you: 0, nextCall: 0, wordsB: -1, flight: [], shout: invalid, report: invalid, best: 0, logs: [], stats: [], msg: invalid, trail: invalid, extra: 0, paused: false, waking: invalid, askSpan: invalid })
    for i = 0 to 14
        g.want[i] = ["", 0]
    end for
    for each f in g.air
        f[4] = 9.0
    end for
    LiveClockReady(g)
    LiveStart(g)
end sub

' How close was that press to the beat?
sub LiveTap(g as Object)
    if not g.playing or g.paused then return
    t = g.t
    if g.o.capture = invalid then t = g.base + g.clock.TotalMilliseconds() / 1000.0
    off = 9.0
    for i = LiveMax(0, g.b - 1) to LiveMin(g.song.beats.count() - 1, g.b + 2)
        d = t - g.song.beats[i]
        if Abs(d) < Abs(off) then off = d
    end for
    ms = Cint(off * 1000)
    g.taps = g.taps + 1
    g.offs.push(ms)
    txt = "a little early"
    if ms > 0 then txt = "a little late"
    if Abs(ms) <= 70 then txt = "YES!"
    if Abs(ms) <= 30 then txt = "GOOD DOG!"
    if Abs(ms) <= 70 then g.good = g.good + 1
    sign = "  "
    if ms > 0 then sign = "  +"
    LiveNote(g, txt, sign + ms.ToStr() + " ms")
    LiveBurst(g, 300 + Rnd(680), 420, 9)
end sub

sub LiveAsk(g as Object, i as Integer)
    if g.o.quiet <> invalid then return
    a = g.asks[i]
    x = CreateObject("roUrlTransfer")
    x.SetCertificatesFile("common:/certs/ca-bundle.crt")
    x.SetUrl(a.url)
    x.EnableEncodings(true)
    x.SetMessagePort(g.port)
    id = x.GetIdentity().ToStr()
    file = "tmp:/answer" + i.ToStr()
    g.calls[id] = { id: id, x: x, clock: CreateObject("roTimespan"), file: file }
    g.calls[id].to = i
    g.flight[i] = { out: g.t, home: invalid, ms: "" }
    LiveLog(g, "> " + a.name, 1)
    if not x.AsyncGetToFile(file) then LiveLog(g, "< no answer", 4)
end sub

function LiveSize(file as String) as String
    info = CreateObject("roFileSystem").Stat(file)
    if info = invalid or info.size = invalid then return ""
    if info.size < 1024 then return " " + info.size.ToStr() + " bytes"
    return " " + (info.size \ 1024).ToStr() + " KB"
end function

sub LiveLog(g as Object, txt as String, tone as Integer)
    g.logs.push([txt, g.color[tone]])
end sub

' NIST's atomic clock, asked once for each show.
sub LiveClockReady(g as Object)
    if g.o.quiet <> invalid then return
    to1 = CreateObject("roSocketAddress")
    if not to1.SetAddress("time.nist.gov:123") then return
    u = CreateObject("roDatagramSocket")
    if u = invalid then return
    u.SetMessagePort(g.port)
    me = CreateObject("roSocketAddress")
    me.SetPort(50000 + Rnd(9000))
    u.SetAddress(me)
    u.SetSendToAddress(to1)
    u.NotifyReadable(true)
    g.udp = u
end sub

sub LiveAskClock(g as Object)
    if g.udp = invalid then return
    ask = CreateObject("roByteArray")
    ask.SetResize(48, false)
    for i = 0 to 47
        ask[i] = 0
    end for
    ask[0] = &h1B
    g.askAt = LiveWallClock()
    g.askSpan = CreateObject("roTimespan")
    g.udp.Send(ask, 0, 48)
    g.flight[2] = { out: g.t, home: invalid, ms: "" }
    LiveLog(g, "> atomic clock (NIST)", 1)
end sub

sub LiveClock(g as Object)
    if g.udp = invalid or g.udp.GetCountRcvBuf() < 48 then return
    a = CreateObject("roByteArray")
    a.SetResize(48, false)
    a[47] = 0
    got = g.udp.Receive(a, 0, 48)
    if got < 48 or g.askSpan = invalid then return
    ms = g.askSpan.TotalMilliseconds()
    seconds# = ((a[40] * 256# + a[41]) * 256# + a[42]) * 256# + a[43]
    part# = (a[44] * 256# + a[45]) / 65536#
    nist# = seconds# - 2208988800# + part#
    off = Cint((g.askAt + ms / 2000# - nist#) * 1000#)
    g.clockOff = off
    LiveLand(g, 2, ms)
    LiveLog(g, "< answer in " + ms.ToStr() + " ms", 2)
    word = " ms behind"
    if off > 0 then word = " ms ahead"
    LiveLog(g, "  this Roku: " + Abs(off).ToStr() + word, 0)
    g.askSpan = invalid
end sub

function LiveWallClock() as Double
    d = CreateObject("roDateTime")
    return d.AsSeconds() + d.GetMilliseconds() / 1000#
end function

' ---------------------------------------------------------------- the end
sub LiveReport(g as Object)
    if g.report = invalid
        g.report = []
        g.report.push(LiveText(tr("{0} drew all of that itself, live.").Replace("{0}", g.model), g.mid1))
        g.report.push(LiveText(tr("{0} pictures, {1} late").Replace("{0}", g.frames.ToStr()).Replace("{1}", g.late.ToStr()), g.mid1))
        if g.limit > 0 then g.report.push(LiveText(tr("Its limit: {0} marigolds at once").Replace("{0}", g.limit.ToStr()), g.mid1))
        if g.best > 0 then g.report.push(LiveText(tr("Fastest answer from our servers: {0} ms").Replace("{0}", g.best.ToStr()), g.mid1))
        if g.taps > 0 then g.report.push(LiveText(tr("On the beat") + ": " + g.good.ToStr() + " / " + g.taps.ToStr(), g.mid1))
        g.report.push(LiveText("Pong:  62  " + g.me.ToStr() + " - " + g.you.ToStr() + "  ½", g.mid1))
        g.again = LiveText(tr("OK: play it again        Back: leave"), g.mid1)
    end if
    s = g.s
    LiveRain(g, 107)
    s.DrawRect(240, 40, 800, 640, &h161616E0)
    s.DrawObject(640 - g.logoBig.GetWidth() \ 2, 70, g.logoBig)
    for i = 0 to g.report.count() - 1
        pic = g.report[i]
        tone = &hEBEBEBFF
        if i = 0 then tone = &hEBE61EFF
        s.DrawObject(640 - pic.GetWidth() \ 2, 262 + i * 50, pic, tone)
    end for
    s.DrawObject(640 - g.again.GetWidth() \ 2, 606, g.again, &h24D4E6FF)
end sub

function LiveMax(a as Dynamic, b as Dynamic) as Dynamic
    if a > b then return a
    return b
end function

function LiveMin(a as Dynamic, b as Dynamic) as Dynamic
    if a < b then return a
    return b
end function
