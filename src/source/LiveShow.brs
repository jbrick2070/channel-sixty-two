' Channel 62 1/2, live. Your Roku draws every picture of this show itself, while the song plays.
' Every number on the screen is measured at that moment. The parts between '@show and '@end are
' also shown on the screen: a line lights up when it has just run (that is what LiveRan is for).

' The channel's own screen stays open underneath. It must not be touched until this function is done.
' o.channelPort: the channel's messages. They are kept for it, and a deep link ends the show.
' o.mode: "watch" (it runs by itself) or "play" (Pong is yours). Without it, the viewer chooses.
function LiveShow(o as Object) as Object
    g = LiveSetup(o)
    if not g.on then return { started: false, held: [] }
    LiveLoad(g)
    LiveChoose(g)
    LiveStart(g)
    while g.on
        LiveListen(g)
        if g.on then LiveFrame(g)
    end while
    g.player.Stop()
    LiveTell(g, "")
    LiveTidy(g)
    if g.textures <> invalid then g.textures.Cleanup()
    result = { started: true, held: g.held, frames: g.frames, late: g.late, limit: g.limit, play: g.play, me: g.me, you: g.you, taps: g.taps, good: g.good, offs: g.offs, mean: g.workSum / LiveMax(1, g.frames), worst: g.worst, clock: g.clockOff, scenes: g.stats, ended: g.ended }
    g.screen = invalid
    return result
end function

' What the servers sent lies in the Roku's memory until the channel ends.
sub LiveTidy(g as Object)
    g.calls = {}
    g.proof = invalid
    for i = 0 to 2
        DeleteFile("tmp:/answer" + i.ToStr())
    end for
end sub

' How many pictures a second this TV shows: "2160p30" is 30, "1080p" is 60.
function LiveHertz() as Integer
    mode = CreateObject("roDeviceInfo").GetVideoMode()
    for each hz in [24, 25, 30, 50]
        if Instr(1, mode, "p" + hz.ToStr()) > 0 or Instr(1, mode, "i" + hz.ToStr()) > 0 then return hz
    end for
    return 60
end function

function LiveSetup(o as Object) as Object
    g = { on: true, o: o, held: [], look: 0, filmUrl: "https://jbrick2070.github.io/channel-sixty-two/live/film-1-", t: -1.0, dt: 0.016, b: -1, p: 0.0, kick: 0.0, base: 0.0, playing: false, paused: false, ended: false }
    g.append({ frames: 0, late: 0, lag: 0.0, n: 0, shown: 0, most: 0, work: 0.0, workSum: 0.0, worst: 0, scene: -1, sceneAt: 0.0, taps: 0, good: 0, offs: [], memory: 0, stats: [] })
    g.append({ me: 0, you: 0, hitB: -1, padL: 300.0, padR: 300.0, play: false, choosing: false, round: -1, smash: -9, ballL: 500, ballR: 780, up: false, down: false, many: 40, limit: 0, limitAt: 0.0, total: 0, gone: 0, threads: [], paint: invalid, testB: -1, turn: 0.0, wordsB: -1, extra: 0, mostExtra: 0, hasFilm: false, powerAt: 0.0, flight: [] })
    g.append({ calls: {}, sums: {}, aloneFor: 0, guide: invalid, lateMs: 25, startedAt: invalid, noSound: false, proof: invalid, fpsText: "", fpsTone: &h30D940FF, fpsClock: CreateObject("roTimespan"), touched: false, lostB: -9, lostSlope: 0.0, lostAt: invalid, serveY: 300, slope: 0.0, scanned: 0, best: 0, nextCall: 0, filmTries: 0, clockOff: invalid, logs: [], line: 0, cut: 0, slide: 0.0, codeY: 0, turnedAt: 0.0, ran: [], heat: {}, msg: invalid, more: "", msgAt: -9.0 })
    if o.film <> invalid then g.filmUrl = o.film
    g.hz = LiveHertz()
    g.lateMs = 1500 \ g.hz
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
    sound = "pkg:/media/live.m4a"
    if o.sound <> invalid then sound = o.sound
    g.player.AddContent({ url: sound, streamFormat: "m4a" })
    ' for people who have the screen read to them
    info = CreateObject("roDeviceInfo")
    if FindMemberFunction(info, "IsAudioGuideEnabled") <> invalid and info.IsAudioGuideEnabled() then g.guide = CreateObject("roAudioGuide")
    g.color = [&hEBE61EFF, &h24D4E6FF, &h30D940FF, &hE040E0FF, &hE64B3CFF, &h6478EBFF, &hEBEBEBFF]
    g.titles = ["Calling our servers", "Pong, on the beat", "How much can your Roku draw?", "The music video, made of code", "Everybody!", "The music video, made of code", "Pong, twice as fast", "All of it at once"]
    g.starts = [0.0, 7.15, 19.5, 26.6, 44.35, 51.45, 63.0, 70.9]
    g.parts = ["answer", "pong", "test", "picture", "words", "picture", "pong", "words"]
    ' who is dancing, like in the music video. -1: marigolds, 0: TVs, 1: spatulas, 2: books, 3: news cameras, 4: fish, 5: everybody
    g.rounds = [[0.0, -1], [26.6, 2], [36.3, 1], [44.35, 4], [47.7, 0], [51.45, 3], [63.0, -1], [70.9, 5]]
    g.together = 75.8
    g.asks = [
        { name: "channel list", url: "https://jbrick2070.github.io/channel-sixty-two/feed-v2.json" }
        { name: "video server", url: "https://vz-7a3163dd-09e.b-cdn.net/bbaf4089-b109-4194-b667-c70340e54185/playlist.m3u8" }
        { name: "a piece of video", url: "https://vz-7a3163dd-09e.b-cdn.net/bbaf4089-b109-4194-b667-c70340e54185/360p/video3.ts" }
    ]
    return g
end function

' ---------------------------------------------------------------- getting ready
sub LiveLoad(g as Object)
    LiveWait(g, tr("Tuning in"))
    g.song = ParseJson(ReadAsciiFile("pkg:/data/live/song.json"))
    g.form = ParseJson(ReadAsciiFile("pkg:/data/live/form.json"))
    LiveLoadPictures(g)
    g.film = []
    g.blend = CreateObject("roBitmap", { width: 130, height: 74, alphaEnable: true })
    g.sheets = []
    g.filmAsks = {}
    LiveAskFilm(g, 0)
    LiveWait(g, tr("Reading my own code"))
    LiveMakeCode(g)
    LiveMakeWords(g)
    LiveLoadTables(g)
    LiveClockReady(g)
    g.fastB = LiveLeftBeat(g, 63.0)
    g.slowB = LiveLeftBeat(g, 70.9)
end sub

' The letters, the flowers, the logo, and the show's own code.
sub LiveLoadPictures(g as Object)
    pic = "pkg:/images/live/"
    g.code = ParseJson(ReadAsciiFile("pkg:/data/live/code.json"))
    g.pages = {}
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
    ' a TV, a spatula, a book, a news camera and a fish
    sheet = CreateObject("roBitmap", pic + "toys.png")
    g.toys = []
    for k = 0 to 4
        toy = []
        for i = 0 to 7
            toy.push(CreateObject("roRegion", sheet, i * 56, k * 56, 56, 56))
        end for
        g.toys.push(toy)
    end for
end sub

' A sine table, flight paths, flowers in the air, and the panel on the right.
sub LiveLoadTables(g as Object)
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
    all = ""
    for each name in ["answer", "pong", "test", "picture", "words"]
        all = all + LiveMakePage(g, name)
    end for
    long = Len(all)
    LiveMakeFall(g, all)
    holes = LiveLetters("pkg:/images/live/holes.png", 10, 16)
    wall = CreateObject("roBitmap", { width: 1290, height: 720, alphaEnable: false })
    k = 0
    g.wall = []
    g.run = []
    for r = 0 to 44
        for i = 0 to 128
            c = Asc(Mid(all, k mod long + 1, 1)) - 32
            k = k + 1
            while c < 1 or c > 94
                c = Asc(Mid(all, k mod long + 1, 1)) - 32
                k = k + 1
            end while
            wall.DrawObject(i * 10, r * 16, holes[c])
        end for
        g.wall.push(CreateObject("roRegion", wall, 0, r * 16, 1290, 16))
        g.run.push(3.0 + ((r * 37) mod 29) * 0.15)     ' faster rows flicker where the film is bright
    end for
    wall.Finish()
end sub

' One page of the code panel. Returns its text.
function LiveMakePage(g as Object, name as String) as String
    tint = [&hC8D2C8FF, &hE070E0FF, &h24D4E6FF, &hEBE61EFF, &h6E9678FF]
    all = ""
    lines = g.code.parts[name].lines
    kinds = g.code.parts[name].kinds
    page = CreateObject("roBitmap", { width: 384, height: LiveMax(23, lines.count()) * 18, alphaEnable: false })
    page.Clear(0)
    for n = 0 to lines.count() - 1
        line = lines[n]
        for i = 0 to Len(line) - 1
            c = Asc(Mid(line, i + 1, 1)) - 32
            if c = 157 then c = 95 ' ½
            if c > 0 and c < 96 then page.DrawObject(4 + i * 9, n * 18, g.small[c], tint[Val(Mid(kinds[n], i + 1, 1), 10)])
        end for
        if Len(line) > 0 then all = all + line.Trim() + " "
    end for
    page.Finish()
    g.pages[name] = page
    return all
end function

' Sixteen strips of falling code, and where each one starts.
sub LiveMakeFall(g as Object, all as String)
    long = Len(all)
    sheet = CreateObject("roBitmap", { width: 192, height: 384, alphaEnable: false })
    sheet.Clear(0)
    g.strips = []
    for k = 0 to 15
        for i = 0 to 15
            c = Asc(Mid(all, (k * 131 + i) mod long + 1, 1)) - 32
            if c > 95 then c = 95 ' ½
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
end sub

' The words of the song, each one a small picture. The Roku's own font draws them.
sub LiveMakeLines(g as Object)
    fonts = CreateObject("roFontRegistry")
    font = fonts.GetDefaultFont(46, true, false)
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
end sub

sub LiveMakeWords(g as Object)
    LiveMakeLines(g)
    fonts = CreateObject("roFontRegistry")
    big = fonts.GetDefaultFont(148, true, false)
    mid1 = fonts.GetDefaultFont(28, true, false)
    g.big = {}
    for each txt in ["WE LIKE YOU!", "YES, EVEN YOU!", "CHANNEL 62½!"]
        g.big[txt] = LiveText(txt, big)
    end for
    g.title = []
    for each txt in g.titles
        g.title.push(LiveFit(tr(txt), 590)) ' the readings on the left end at 604
    end for
    g.said = {}
    for each txt in ["GOOD DOG!", "YES!", "a little early", "a little late", "SMASH!", "62 misses!", "½ misses!", "Up and down: your paddle. OK when the ball hits it: smash!", "Paused"]
        g.said[txt] = LiveFit(tr(txt), 1100)
    end for
    g.onBeat = LiveText(tr("On the beat"), mid1)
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

' The same, but smaller if it would be wider than its place.
function LiveFit(txt as String, room as Integer, size = 28 as Integer) as Object
    fonts = CreateObject("roFontRegistry")
    font = fonts.GetDefaultFont(size, true, false)
    while size > 14 and font.GetOneLineWidth(txt, 1280) > room
        size = size - 2
        font = fonts.GetDefaultFont(size, true, false)
    end while
    return LiveText(txt, font)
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

' Watch it, or play it?
sub LiveChoose(g as Object)
    if not g.on then return
    if g.o.mode <> invalid and g.o.mode <> "choose"
        g.play = (g.o.mode = "play")
        g.o.mode = invalid
    else
        fonts = CreateObject("roFontRegistry")
        g.cards = []
        g.spoken = []
        for each txts in [["Watch", "Your Roku draws it live.", "You see its code run."], ["Play", "Pong, on the beat.", "Your paddle, your score."]]
            card = [LiveText(tr(txts[0]), fonts.GetDefaultFont(60, true, false))]
            for i = 1 to 2
                pic = LiveText(tr(txts[i]), g.mid1)
                if pic.GetWidth() > 376 then pic = LiveText(tr(txts[i]), fonts.GetDefaultFont(21, true, false))
                card.push(pic)
            end for
            g.cards.push(card)
            g.spoken.push(tr(txts[0]) + ". " + tr(txts[1]) + " " + tr(txts[2]))
        end for
        g.cardHint = LiveText(tr("Left or right, then OK"), g.mid1)
        g.choosing = true
        g.since = CreateObject("roTimespan")
        shown = 0
        g.dt = 0.016
        g.whole.Mark()
        g.work1.Mark()
        LiveAlone(g, 10)
        LiveTell(g, g.spoken[LiveMine(g)] + " " + tr("Left or right, then OK"))
        while g.on and g.choosing
            LiveListen(g)
            LiveCards(g)
            shown = shown + 1
            if shown < 4 then g.since.Mark() ' the first pictures can take half a second to appear
            if LiveLeft(g) = 0 then g.choosing = false
        end while
        g.aloneFor = 0
        g.cards = invalid
        LiveTell(g, "")
    end if
    ' in the game, Pong gets the whole screen
    g.ballL = 500
    g.ballR = 780
    if g.play
        g.ballL = 196
        g.ballR = 1084
    end if
end sub

' The card that is chosen now: 0 is Watch, 1 is Play.
function LiveMine(g as Object) as Integer
    if g.play then return 1
    return 0
end function

' Said aloud, if the Roku's Audio Guide is on. "" stops it.
sub LiveTell(g as Object, txt as String)
    if g.guide = invalid then return
    g.guide.Flush()
    if txt <> "" then g.guide.Say(txt, true, false)
end sub

' If nobody presses a button for this many seconds, the show goes on by itself.
' Not on a Roku where auto-play is off or the Audio Guide is on: there it waits.
sub LiveAlone(g as Object, seconds as Integer)
    g.aloneFor = 0
    if g.guide <> invalid then return
    info = CreateObject("roDeviceInfo")
    if FindMemberFunction(info, "IsAutoplayEnabled") <> invalid and not info.IsAutoplayEnabled() then return
    g.aloneFor = seconds
    g.alone = CreateObject("roTimespan")
end sub

' How many of them are left, or -1.
function LiveLeft(g as Object) as Integer
    if g.aloneFor = 0 then return -1
    return LiveMax(0, g.aloneFor - Int(g.alone.TotalMilliseconds() / 1000))
end function

sub LiveCards(g as Object)
    s = g.s
    s.Clear(&h161616FF)
    LiveRain(g, 107)
    s.DrawRect(180, 60, 920, 600, &h161616E0)
    s.DrawObject(640 - g.logoBig.GetWidth() \ 2, 84, g.logoBig)
    for i = 0 to 1
        x = 220 + i * 440
        mine = (g.play = (i = 1))
        if mine
            s.DrawRect(x - 6, 270, 412, 272, &hEBE61EFF)
        end if
        s.DrawRect(x, 276, 400, 260, &h2A1D4AFF)
        for k = 0 to 2
            pic = g.cards[i][k]
            tone = &hB4B4B4FF
            if mine then tone = &hEBEBEBFF
            if mine and k = 0 then tone = &hEBE61EFF
            s.DrawObject(x + 200 - pic.GetWidth() \ 2, 292 + k * 44 + LiveMin(k, 1) * 34, pic, tone)
        end for
        if mine
            s.DrawObject(x + 164, 458, g.f72[Int(g.whole.TotalMilliseconds() / 90) mod 8])
            if LiveLeft(g) > 0 then LiveDigits(g, LiveLeft(g).ToStr(), x + 290, 474, &hEBE61EFF)
        end if
    end for
    s.DrawObject(640 - g.cardHint.GetWidth() \ 2, 584, g.cardHint, &h24D4E6FF)
    LiveSmallFps(g)
    LiveFlip(g)
    g.bars[g.barAt] = g.work1.TotalMilliseconds()
    g.barAt = (g.barAt + 1) mod 60
    g.work1.Mark()
end sub

sub LiveStart(g as Object)
    if not g.on then return
    g.t = -1.0
    if g.o.from <> invalid then g.t = g.o.from
    g.padL = LiveSpot(g, 0)
    g.padR = LiveSpot(g, 2)
    g.base = LiveMax(0.0, g.t)
    if g.o.capture = invalid
        g.startedAt = CreateObject("roTimespan")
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
        if LiveLeft(g) = 0 then g.on = false
    else if g.play
        LiveGame(g)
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
        if k = 6 then LiveCrowd(g, LiveMin(204, more))
        if k = 7
            LiveSnow(g, LiveMin(70, more \ 4))
            most = 272
            if g.t >= g.together then most = 136
            LiveCrowd(g, LiveMin(most, more * 3 \ 4))
        end if
        if k = 0 then LiveCalls(g)
        if k = 1 or k = 6 then LivePong(g)
        if k = 7 and g.t >= g.together
            LiveTogether(g)
        else if k = 4 or k = 7
            LiveWords(g)
        end if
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

' The same show as a game: Pong across the whole screen, and it is yours.
sub LiveGame(g as Object)
    k = g.look
    more = g.extra
    if k = 2 then LiveTest(g)
    if (k = 3 or k >= 5) and g.hasFilm then LivePicture(g)
    if k < 2 or k = 4 or (k > 5 and not g.hasFilm) then LiveRain(g, more \ 2)
    if k > 0 and k <> 2 and k <> 3 and k <> 5 then LiveCrowd(g, LiveMin(238, more \ 2))
    if g.t >= g.together
        LiveTogether(g)
    else if g.b >= 0
        LivePong(g)
    end if
    LiveSing(g)
    LiveTop(g)
    LiveAir(g)
    LiveSay(g)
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
    g.bars[g.barAt] = all
    g.barAt = (g.barAt + 1) mod 60
    if g.t < 0 or g.ended or g.paused then return
    g.frames = g.frames + 1
    g.workSum = g.workSum + ms
    g.work = g.work * 0.9 + ms * 0.1
    if ms > g.worst then g.worst = ms
    if g.n > g.most then g.most = g.n
    g.lag = g.lag * 0.95
    if g.o.capture <> invalid then all = 16
    if all > g.lateMs
        g.late = g.late + 1
        g.lag = g.lag + 1
        g.sceneLate = g.sceneLate + 1
    end if
    g.sceneFrames = g.sceneFrames + 1
    if ms > g.sceneWorst then g.sceneWorst = ms
    g.sceneSum = g.sceneSum + ms
end sub

' The song's clock and the beat.
sub LiveTime(g as Object)
    old = g.t
    if not g.playing and g.startedAt <> invalid and g.startedAt.TotalMilliseconds() > 8000 then LiveSilent(g)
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
        if g.b mod 8 = 0 and g.scene > 0
            i = (g.b \ 8) mod 2
            if g.b = 24 or g.b = 136 then i = 2
            LiveAsk(g, i)
        end if
        if g.b > 0 and g.scanned < 5 then LiveScan(g)
    end while
    if g.b >= 0 and g.b < last
        g.p = (g.t - beats[g.b]) / (beats[g.b + 1] - beats[g.b])
        g.kick = (1.0 - g.p) * (1.0 - g.p)
    else
        g.p = 0.0
        g.kick = 0.0
    end if
end sub

' Which part of the show this is, and what has to happen now.
sub LiveTick(g as Object)
    LiveTime(g)
    k = 0
    while k < 7 and g.t >= g.starts[k + 1]
        k = k + 1
    end while
    if k <> g.scene then LiveScene(g, k)
    for each r in g.rounds
        if g.t >= r[0] then g.round = r[1]
    end for
    if g.t > g.song.length and not g.ended
        g.ended = true
        g.since = CreateObject("roTimespan")
        LiveAlone(g, 15)
        LiveStats(g)
        print "LIVE done on "; g.model; ": "; g.frames; " pictures, late "; g.late; ", limit "; g.limit; ", most things "; g.most; ", most extra "; g.mostExtra; ", code ms "; g.workSum / LiveMax(1, g.frames); ", worst "; g.worst; ", clock "; g.clockOff; ", MB free "; g.memory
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
    g.codeY = 0
    g.turnedAt = g.t
    g.lastRan = invalid
    g.extra = LiveMin(g.extra, 100)
    ' in the game, Pong just goes on. Otherwise it starts with the ball already flying
    if not g.play and g.b >= 0 then g.hitB = g.b - g.b mod LiveEvery(g, g.b)
    g.shout = invalid
    if k = 2
        g.many = 220
        ' a TV that shows 30 pictures a second isn't late: only slower than that is
        if g.late * 2 > g.frames then g.lateMs = 42
        g.limit = 0
        g.total = 0
        g.gone = 0
        g.testB = g.b
        g.lag = 0.0
    end if
    if k = 0 and g.play
        help = "Up and down: your paddle. OK when the ball hits it: smash!"
        LiveNote(g, help)
        LiveTell(g, tr(help))
    end if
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

' A crowd of marigolds, or whoever's round it is. Rows further back are higher up, smaller and darker.
' Everybody jumps on the beat.
sub LiveCrowd(g as Object, many as Integer)
    s = g.s
    sn = g.sn
    jump = 8 * g.sn[Int(g.p * 512) and 1023]
    wave = Int(g.t * 300)
    turn = Int(g.t * 3)
    who = g.round
    for i = many - 1 to 0 step -1
        row = i \ 34
        col = i mod 34
        hop = 6 * sn[(col * 61 + row * 170 + wave) and 1023]
        if (col + row + g.b) mod 2 = 0 then hop = hop + jump
        x = col * 40 - 40 + (row mod 2) * 20
        if row > 4
            s.DrawObject(x + 8, 690 - row * 25 - hop, g.f24[(turn + i) and 7], &h969696FF)
        else if who < 0 or (who = 5 and (col + row * 4) mod 5 <> 4)
            s.DrawObject(x, 676 - row * 25 - hop, g.f40[(turn + i) and 7], &hFFFFFFFF - (row * &h16161600))
        else
            toy = who
            if who = 5 then toy = (col \ 5 + row) mod 5
            s.DrawObject(x - 8, 664 - row * 25 - hop * 0.4, g.toys[toy][(turn + i) and 7], &hFFFFFFFF - (row * &h16161600))
        end if
    end for
    g.n = g.n + many
end sub

' Marigolds, or whoever's round it is, falling gently over everything.
sub LiveSnow(g as Object, many as Integer)
    s = g.s
    sn = g.sn
    t = g.t * 60
    turn = Int(g.t * 9)
    who = g.round
    for i = 0 to many - 1
        place = g.spread[i]
        down = t * (1.0 + (i and 7) * 0.22) + place[1]
        x = place[0] + 26 * sn[(i * 90 + Int(t * 4)) and 1023]
        if who >= 0 and who < 5
            ' slower than flowers: they are bigger, and mustn't flicker
            s.DrawObject(x - 36, Int(down * 0.7) mod 800 - 66, g.toys[who][(turn \ 3 + i) and 7])
        else
            s.DrawObject(x - 20, Int(down) mod 760 - 36, g.f24[(turn + i) and 7])
        end if
    end for
    g.n = g.n + many
end sub

' The end: everybody hops up to a place of their own, the highest first, and together they are the 62½.
' They fade in just below it: if they ran across the picture, it would flicker.
sub LiveTogether(g as Object)
    s = g.s
    sn = g.sn
    since = g.t - g.together
    s.DrawRect(120, 92, 1040, 444, &h16161600 + Int(200 * LiveMin(1, since * 2)))
    turn = Int(g.t * 3)
    wave = Int(g.t * 300)
    form = g.form
    for i = 0 to form.count() - 1
        q = LiveMin(1, (since - (form[i][1] - 120) * 0.005 - (i and 7) * 0.03) * 1.4)
        if q > 0
            q = q * (2 - q)
            x = form[i][0]
            y = form[i][1] + 60 * (1 - q) - 5 * sn[(x * 2 + wave) and 1023] - 3 * g.kick
            tone = &hFFFFFF00 + Int(255 * q)
            k = i mod 6
            if k = 5
                s.DrawObject(x - 20, y - 20, g.f40[(turn + i) and 7], tone)
            else
                s.DrawObject(x - 28, y - 28, g.toys[k][(turn + i) and 7], tone)
            end if
        end if
    end for
    g.n = g.n + form.count()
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
        if c.to = 2
            LiveStream(g, c, ms)
        else if size <> ""
            sha = CreateObject("roEVPDigest")
            sha.Setup("sha256")
            g.proof = { file: c.file, at: 0, sha: sha }
        end if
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

' A piece of video: how fast was it?
sub LiveStream(g, c, ms)
    file = CreateObject("roFileSystem").Stat(c.file)
    if LiveSize(c.file) = "" then return
    speed = Int(file.size * 8 / LiveMax(ms, 1) / 100)
    txt = Str(speed / 10).Trim() : LiveRan(g, 6)
    LiveLog(g, "  stream: " + txt + " Mbit/s", 0)
end sub

' A checksum of what really arrived: 16 KB
' for each picture, so that none is late.
sub LiveProof(g)
    c = g.proof
    if c = invalid then return
    data = CreateObject("roByteArray")
    data.ReadFile(c.file, c.at, 16384)
    c.at = c.at + data.Count()
    if data.Count() > 0 then c.sha.Update(data)
    if data.Count() = 16384 then return
    sum = Left(c.sha.Final(), 10)
    was = g.sums[c.file]
    txt = ""
    if was = sum
        txt = " same" : LiveRan(g, 7)
    end if
    g.sums[c.file] = sum : LiveRan(g, 8)
    LiveLog(g, "  sha256 " + sum + txt, 0)
    g.proof = invalid
end sub

' A look at the Roku itself, a line a beat.
' No names or addresses: it's on a TV.
sub LiveScan(g)
    info = CreateObject("roDeviceInfo")
    v = info.GetOSVersion()
    os = v.major + "." + v.minor + "." + v.revision
    net = "Wi-Fi"
    if info.GetConnectionType() = "WiredConnection"
        net = "cable"
    end if
    list = ["> device scan"]
    list.push("  " + g.model)
    list.push("  Roku OS " + os)
    list.push("  " + "TV at " + info.GetVideoMode())
    list.push("  online by " + net)
    tone = 0
    if g.scanned = 0 then tone = 1
    LiveLog(g, Left(list[g.scanned], 29), tone)
    g.scanned = g.scanned + 1 : LiveRan(g, 9)
end sub
'@end

'@show pong
' Pong. The song decides when the ball hits.
sub LivePong(g)
    k = LiveEvery(g, g.b)
    b = g.b - g.b mod k
    q = (g.b - b + g.p) / k
    left = (b \ k) mod 2 = 0
    y0 = LiveSpot(g, b)
    y1 = LiveSpot(g, b + k)
    if g.hitB <> b
        g.hitB = b
        LiveHit(g, left, y0) : LiveRan(g, 10)
        if g.play then LiveKeep(g, left, y0, y1)
    end if
    LivePaddles(g, left, y0, y1, q)
    if g.lostB = b
        q = LiveLost(g, left, y0, q, k)
        y0 = g.serveY
    end if
    if q < 0 then return
    wide = g.ballR - g.ballL
    x = g.ballL + wide * q
    if not left then x = g.ballR - wide * q
    g.slope = y1 - y0
    LiveBall(g, x, y0 + g.slope * q) : LiveRan(g, 11)
end sub

' Nobody hit it: it flies on, and it's gone.
' Then a new one is served from that side.
' It flies faster, to be on the beat again.
function LiveLost(g, left, y0, q, k)
    start = 0.2 + 0.15 * k
    if q < 0.28
        x = (g.ballR - g.ballL) * q
        if left then x = -x
        x = x + LiveSide(g, left)
        y = y0 + g.lostSlope * q
        LiveBall(g, x, y) : LiveRan(g, 15)
        g.lostAt = [x, y]
        return -1
    end if
    if g.lostAt <> invalid
        LiveBurst(g, g.lostAt[0], g.lostAt[1], 6)
        LiveRan(g, 16)
        g.lostAt = invalid
        g.trail = invalid
    end if
    if q < start
        g.serveY = g.padR
        if left then g.serveY = g.padL
        return 0
    end if
    return (q - start) / (1 - start)
end function

sub LiveHit(g, left, y)
    if left and Abs(g.padL - y) > 62
        LiveLose(g)
        g.you = g.you + 1 : LiveRan(g, 12)
        LiveNote(g, "62 misses!")
    else if not left and LiveNoReturn(g, g.b)
        LiveLose(g)
        g.me = g.me + 1 : LiveRan(g, 13)
        LiveNote(g, "½ misses!")
    else
        LiveBurst(g, LiveSide(g, left), y, 4)
        LiveRan(g, 14)
    end if
end sub

' ½ can't return a smash.
function LiveNoReturn(g, b)
    if g.play then return g.smash = b - LiveEvery(g, b - 1)
    return b mod 7 = 3
end function
'@end

' A hit on every second beat. Twice as fast, it's on every beat. It changes when the ball is on the left.
function LiveEvery(g as Object, b as Integer) as Integer
    if b >= g.fastB and b < g.slowB then return 1
    return 2
end function

' The first beat from this second on at which the ball is on the left.
function LiveLeftBeat(g as Object, t as Float) as Integer
    i = 0
    while i < g.song.beats.count() - 5 and g.song.beats[i] < t
        i = i + 4
    end while
    return i
end function

' Every flight of the ball is remembered: it becomes a thread in the painting.
sub LiveKeep(g as Object, left as Boolean, y0 as Float, y1 as Float)
    bend = 0.0
    if left then bend = g.padL - y0
    g.threads.push({ b: g.hitB, left: left, y0: y0, y1: y1, bend: bend, smash: (g.smash = g.hitB), lost: (g.lostB = g.hitB), tone: g.color[(g.hitB \ 6) mod 6], flowers: [] })
end sub

' Early presses bend the thread up, late ones down. A flower grows where the ball was.
sub LiveBend(g as Object, ms as Integer)
    if g.threads.count() = 0 or g.t >= g.together then return
    t = g.threads.peek()
    t.bend = LiveMax(-150, LiveMin(150, t.bend + ms / 2))
    if g.smash = t.b then t.smash = true
    if Abs(ms) <= 70 then t.flowers.push(LiveMin(1, (g.b - t.b + g.p) / LiveEvery(g, t.b)))
end sub

' The painting: 40 threads a second, until the whole game is in it. Then the flowers bloom.
sub LivePaint(g as Object)
    if g.paint = invalid
        g.paint = CreateObject("roBitmap", { width: 560, height: 315, alphaEnable: true })
        g.paint.Clear(&h1D1634FF)
        g.painted = 0
        g.blooms = []
        g.paintAt = CreateObject("roTimespan")
    end if
    done = 0
    while g.painted < g.threads.count() and g.painted < g.paintAt.TotalMilliseconds() \ 25 and done < 2
        LiveThread(g, g.threads[g.painted])
        g.painted = g.painted + 1
        done = done + 1
    end while
    if done = 0 and g.painted = g.threads.count() and g.blooms.count() > 0
        at = g.blooms.shift()
        g.paint.DrawObject(at[0] - 12, at[1] - 12, g.f24[g.blooms.count() mod 8])
    end if
end sub

sub LiveThread(g as Object, t as Object)
    p = g.paint
    x0 = 0.0
    wide = 560.0
    if not t.left
        x0 = 560.0
        wide = -560.0
    end if
    y0 = (t.y0 - 96) * 0.75
    y1 = (t.y1 - 96) * 0.75
    mid = (y0 + y1) / 2 + t.bend * 1.6
    fan = 0
    if t.smash then fan = 3
    for f = -fan to fan
        x = x0
        y = y0
        for i = 1 to 28
            u = i / 28
            u1 = x0 + wide * u
            v1 = (1 - u) * (1 - u) * y0 + 2 * u * (1 - u) * (mid + f * 34) + u * u * y1
            if f = 0
                ' a breath of color between the thread and the straight way
                v = y0 + (y1 - y0) * u
                p.DrawRect(LiveMin(x, u1), LiveMin(v, v1), 20, Abs(v1 - v), t.tone - 233)
            end if
            p.DrawLine(x, y, u1, v1, t.tone - 60)
            p.DrawLine(x, y + 1, u1, v1 + 1, t.tone - 60)
            p.DrawLine(x, y + 2, u1, v1 + 2, t.tone - 150)
            x = u1
            y = v1
        end for
    end for
    if t.lost
        ' a miss: the ball burst here
        for i = 0 to 14
            a = (i * 68) and 1023
            far = 26 + (i * 37) mod 44
            p.DrawLine(x0, y0, x0 + g.cs[a] * far, y0 + g.sn[a] * far, &hE64B3CFF)
        end for
    end if
    for each u in t.flowers
        v1 = (1 - u) * (1 - u) * y0 + 2 * u * (1 - u) * mid + u * u * y1
        g.blooms.push([LiveMax(20, LiveMin(540, x0 + wide * u)), LiveMax(20, LiveMin(295, v1))])
    end for
end sub

sub LiveLose(g as Object)
    g.lostB = g.hitB
    if g.smash = g.hitB then g.smash = -9 ' pressed early, but then it missed
    g.lostSlope = g.slope
    g.serveY = 300
end sub

function LiveSpot(g as Object, i as Integer) as Integer
    return g.song.spots[i mod 64]
end function

function LiveSide(g as Object, left as Boolean) as Integer
    if left then return g.ballL - 10
    return g.ballR + 10
end function

sub LivePaddles(g as Object, left as Boolean, y0 as Float, y1 as Float, q as Float)
    s = g.s
    s.DrawRect(g.ballL - 36, 96, g.ballR - g.ballL + 72, 420, &h161616B0)
    for i = 0 to 9
        s.DrawRect(637, 104 + i * 42, 6, 22, &hEBEBEB60)
    end for
    if g.up or g.down then g.touched = true
    if g.play and (g.touched or g.scene > 0)
        ' yours. Until you touch it, it moves by itself for the first seconds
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
    if left
        if LiveNoReturn(g, g.hitB + LiveEvery(g, g.hitB))
            goal = y1 - 150
            if y1 < 300 then goal = y1 + 150
        end if
    else
        goal = y0
        if LiveNoReturn(g, g.hitB) then goal = g.padR
        if q > 0.35 then goal = 300
    end if
    g.padR = g.padR + (goal - g.padR) * LiveMin(1.0, g.dt * 11)
    s.DrawRect(g.ballL - 28, g.padL - 52, 14, 104, &hEBE61EFF)
    s.DrawRect(g.ballR + 14, g.padR - 52, 14, 104, &hE040E0FF)
    LiveDigits(g, g.me.ToStr(), 600 - Len(g.me.ToStr()) * 34, 108, &hEBE61EFF)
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
    if g.lag >= 2 and g.total = 0
        g.many = LiveMax(40, g.many - g.many \ 6)
        LiveRan(g, 21)
        g.limit = g.many
        g.limitAt = g.t
        g.lag = 0
    else if g.b > g.testB and g.limit + g.total = 0
        g.testB = g.b
        g.many = g.many + 24 + g.many \ 7 : LiveRan(g, 20)
    end if
    spin = 11
    if g.total > 0 then spin = 3
    g.turn = g.turn + g.dt * spin
    turn = Int(g.turn)
    w = Int(g.t * 7)
    s = g.s : f = g.f24 : rad = g.rad
    cs = g.cs : sn = g.sn
    for i = g.gone to g.many - 1
        a = (i * 61 + turn * (2 + i mod 3)) and 1023
        r = rad[i and 255]
        x = 628 + cs[a] * r * 1.15
        y = 296 + sn[a] * r * 0.62
        s.DrawObject(x, y, f[(i + w) and 7])
    end for
    g.n = g.n + g.many : LiveRan(g, 22)
    if g.total > 0
        LiveWrite(g) : LiveRan(g, 23)
    else
        LiveMeasured(g)
    end if
end sub

' Now they count themselves. If 968 were
' drawn, 968 marigolds write 968.
sub LiveWrite(g)
    n = g.total
    go = Int((g.t - g.writeAt) * n / 1.3)
    LiveLeave(g, LiveMin(n, go), n) : LiveRan(g, 24)
    w = Int(g.t * 7)
    s = g.s : f = g.f24 : t = g.t
    x = g.toX : y = g.toY
    for i = 0 to g.home - 1
        s.DrawObject(x[i], y[i], f[(i + w) and 7])
    end for
    x0 = g.outX : y0 = g.outY : at = g.leftAt
    for i = g.home to g.gone - 1
        q = 1 - (t - at[i]) * 7
        if q <= 0
            q = 0 : g.home = i + 1
        end if
        q = q * q
        ' faint in flight: so many bright ones
        ' at once would flicker
        s.DrawObject(x[i] + (x0[i] - x[i]) * q, y[i] + (y0[i] - y[i]) * q, f[(i + w) and 7], &hFFFFFF48)
    end for
    txt = g.home.ToStr() : LiveRan(g, 25)
    x = 640 - Len(txt) * 17
    LiveDigits(g, txt, x, 452, &hEBE61EFF)
end sub
'@end

' The limit is known (or time is up): where does each marigold belong?
sub LiveMeasured(g as Object)
    if g.t < 24.2 and (g.limit = 0 or g.t - g.limitAt < 0.3) then return
    shapes = [[14, 17, 17, 17, 17, 17, 14], [4, 12, 4, 4, 4, 4, 14], [14, 17, 1, 2, 4, 8, 31], [14, 17, 1, 6, 1, 17, 14], [2, 6, 10, 18, 31, 2, 2], [31, 16, 30, 1, 1, 17, 14], [6, 8, 16, 30, 17, 17, 14], [31, 1, 2, 4, 8, 8, 8], [14, 17, 17, 14, 17, 17, 14], [14, 17, 17, 15, 1, 2, 12]]
    txt = g.many.ToStr()
    left = 640 - (Len(txt) * 6 - 1) * 22
    g.cells = []
    for i = 0 to Len(txt) - 1
        shape = shapes[Asc(Mid(txt, i + 1, 1)) - 48]
        for row = 0 to 6
            bit = 16
            for col = 0 to 4
                if (shape[row] and bit) > 0 then g.cells.push([left + (i * 6 + col) * 44, 118 + row * 44])
                bit = bit \ 2
            end for
        end for
    end for
    g.append({ total: g.many, writeAt: g.t, gone: 0, home: 0, toX: [], toY: [], outX: [], outY: [], leftAt: [] })
end sub

' Some more of them leave the swarm, each for its place in the number.
sub LiveLeave(g as Object, go as Integer, n as Integer)
    cells = g.cells
    many = cells.count()
    turn = Int(g.turn)
    x = g.toX : y = g.toY : x0 = g.outX : y0 = g.outY : at = g.leftAt
    for i = g.gone to go - 1
        a = (i * 61 + turn * (2 + i mod 3)) and 1023
        r = g.rad[i and 255]
        x0.push(628 + g.cs[a] * r * 1.15)
        y0.push(296 + g.sn[a] * r * 0.62)
        cell = cells[i * many \ n]
        x.push(cell[0] + (i * 9) mod 44 - 12)
        y.push(cell[1] + (i * 15) mod 44 - 12)
        at.push(g.t)
    end for
    g.gone = LiveMax(g.gone, go)
end sub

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
    ' two pictures become one while they're small
    mix = &hFFFFFF00 + Int((k - n) * 255)
    g.blend.DrawObject(0, 0, g.film[n])
    g.blend.DrawObject(0, 0, g.film[n + 1], mix)
    z = 10.0 + 0.2 * g.kick
    x = 640 - 65 * z
    y = 360 - 37 * z
    g.s.SetAlphaEnable(false)
    g.s.DrawScaledObject(x, y, z, z, g.blend) : LiveRan(g, 31)
    g.s.SetAlphaEnable(true)
    ' a new scene: the wall lets more through
    a = LiveMin(1, LiveMax(0, g.t - c.at - 2))
    wall = &hFFFFFF00 + Int(75 + 65 * a)
    for r = 0 to 44
        o = Int(g.t * g.run[r]) + r * 197
        o = o mod 1290
        y = r * 16
        g.s.DrawObject(-o, y, g.wall[r], wall)
        g.s.DrawObject(1290 - o, y, g.wall[r], wall)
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
        LiveBurst(g, 200 + Rnd(880), 450, 8) : LiveRan(g, 41)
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
    k = 0
    for each f in g.air
        k = k + 1
        if f[4] < 1.5
            f[4] = f[4] + dt
            f[3] = f[3] + 620 * dt
            f[0] = f[0] + f[2] * dt
            f[1] = f[1] + f[3] * dt
            if g.round >= 0 and k mod 3 = 0
                toy = g.round
                if toy = 5 then toy = (k \ 3) mod 5
                g.s.DrawObject(f[0] - 28, f[1] - 28, g.toys[toy][Int(f[4] * 12) mod 8])
            else
                g.s.DrawObject(f[0] - 20, f[1] - 20, g.f40[Int(f[4] * 20) mod 8])
            end if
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
    if g.scene = 2 and g.total > 0 then goal = 1.0
    if g.scene = 4 then goal = 1.0
    if g.scene = 7 then goal = 1.0
    if g.look = 3 and g.t - g.sceneAt > 4.4 then goal = 1.0
    if g.look = 5 and g.t - g.sceneAt < 5.4 then goal = 1.0
    ' they come back in one cut: letters that slide across a bright picture flicker
    if goal = 0 then g.slide = 0.0
    g.slide = g.slide + (goal - g.slide) * LiveMin(1.0, g.dt * 7)
    if g.slide > 0.985 then return
    LiveCode(g, g.parts[g.look], Int(g.slide * 460))
    LiveGauges(g, Int(g.slide * 460))
end sub

' The code that is running now.
sub LiveCode(g as Object, part as String, off as Integer)
    s = g.s
    s.DrawRect(64 - off, 96, 384, 420, &h161616D8)
    page = g.pages[part]
    ' it turns the page when a line further away runs. It doesn't scroll: fast text flickers
    if g.lastRan <> invalid and g.code.marks[g.lastRan][0] = part and g.t - g.turnedAt > 1.2
        y = g.code.marks[g.lastRan][1] * 18
        if y < g.codeY or y > g.codeY + 396
            g.codeY = LiveMax(0, LiveMin(y - 216, page.GetHeight() - 414))
            g.turnedAt = g.t
        end if
    end if
    top = g.codeY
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
end sub

' What is measured now.
sub LiveGauges(g as Object, off as Integer)
    s = g.s
    x = 948 + off
    s.DrawRect(x - 10, 96, 288, 420, &h161616D8)
    LiveDigits(g, g.fpsText, x, 100, g.fpsTone)
    s.DrawRect(x, 166 + 33, 240, 1, &hEBEBEB50)
    bars = g.bars
    at = g.barAt
    for i = 0 to 59
        h = bars[(at + i) mod 60]
        tone = &h30D940FF
        if h > g.lateMs then tone = &hE64B3CFF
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

' Pictures a second, from the last 60 pictures.
sub LiveFps(g as Object)
    sum = 0
    many = 0
    for each ms in g.bars
        sum = sum + ms
        if ms > 0 then many = many + 1
    end for
    fps = 0.0
    if sum > 0 then fps = LiveMin(60.0, 1000.0 * many / sum)
    g.fpsText = Str(Int(fps * 10 + 0.5) / 10).Trim()
    if Instr(1, g.fpsText, ".") = 0 then g.fpsText = g.fpsText + ".0"
    g.fpsTone = &h30D940FF
    if fps < g.hz * 0.83 then g.fpsTone = &hE64B3CFF
end sub

' Before and after the show, the number stays on the screen too.
sub LiveSmallFps(g as Object)
    if g.fpsClock.TotalMilliseconds() > 250
        g.fpsClock.Mark()
        LiveFps(g)
    end if
    g.s.DrawRect(182, 44, 206, 28, &h161616FF)
    LiveLine(g, g.s, g.fpsText + " pictures a second", 190, 50, g.fpsTone)
end sub

sub LiveNumbers(g as Object)
    if g.numbersAt <> invalid and g.t - g.numbersAt < 0.25 and g.t >= g.numbersAt then return
    g.numbersAt = g.t
    LiveFps(g)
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
    if g.slide > 0.5 or g.play then LiveLine(g, s, g.fpsText + " pictures a second, " + g.shown.ToStr() + " things, drawn live", 190, 50, &h30D940FF)
    pic = g.title[g.look]
    if g.play and g.scene > 0
        ' your score on the beat
        pic = g.onBeat
        txt = g.good.ToStr() + " / " + g.taps.ToStr()
        for i = 1 to Len(txt)
            s.DrawObject(1216 + (i - 1 - Len(txt)) * 12, 46, g.letters[Asc(Mid(txt, i, 1)) - 32], &hEBE61EFF)
        end for
        s.DrawObject(1204 - Len(txt) * 12 - pic.GetWidth(), 42, pic, &h24D4E6FF)
        g.n = g.n + Len(txt) + 3
        return
    end if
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
    if id <> 11 and id <> 22 and id <> 24 and id <> 25 and id <> 31 and id <> 42 and (id < 52 or id > 54) and id <> 56 then g.lastRan = k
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
    LiveProof(g)
    if g.askSpan <> invalid then LiveClock(g)
    if g.waking <> invalid and g.waking.TotalMilliseconds() > 700 then LiveWake(g)
    if g.o.eachPicture <> invalid then g.o.eachPicture(g)
end sub

sub LivePlayer(g as Object, e as Object)
    if e.isStatusMessage() and e.GetMessage() = "start of play"
        if g.noSound
            g.player.Stop() ' too late: the show is running without it
        else
            g.clock.Mark()
            g.playing = true
        end if
    else if e.isResumed()
        LiveWake(g)
    else if e.isRequestFailed()
        LiveSilent(g)
    else if e.isFullResult()
        print "LIVE the song ended at "; g.base + g.clock.TotalMilliseconds() / 1000.0
    end if
end sub

' No sound: the show goes on by the Roku's own clock.
sub LiveSilent(g as Object)
    if not g.playing
        g.clock.Mark()
        g.playing = true
    end if
    g.noSound = true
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
    if k < 100 and g.aloneFor > 0 then g.alone.Mark() ' somebody is there: count again
    if g.o.anyKeyEnds <> invalid
        if k < 100 then g.on = false
    else if k = 0
        g.on = false
    else if g.choosing
        if k = 4 or k = 5
            g.play = (k = 5)
            LiveTell(g, g.spoken[LiveMine(g)])
        end if
        ' a second OK from the menu, or from the results, isn't a choice yet
        if (k = 6 or k = 13) and g.since.TotalMilliseconds() > 400 then g.choosing = false
    else if g.ended
        if k = 6 and LiveSettled(g) then LiveAgain(g)
    else if k = 13 or (k = 6 and not g.play)
        LivePause(g)
    else if g.play
        if k = 6 then LiveTap(g)
        if k = 2 or k = 3
            g.up = (k = 2)
            g.down = (k = 3)
        end if
        if k = 102 then g.up = false
        if k = 103 then g.down = false
    else if k > 1 and k < 6
        ' watching: nothing to do, but it notices
        LiveLog(g, "> you pressed " + ["up", "down", "left", "right"][k - 2], 3)
        LiveBurst(g, 300 + Rnd(680), 420, 5)
    end if
end sub

' Many people still press OK on the beat when the song ends. That mustn't take the results away.
function LiveSettled(g as Object) as Boolean
    return g.since.TotalMilliseconds() > 2000
end function

sub LivePause(g as Object)
    if g.paused
        ' the clock runs again when the player says that the sound does
        g.player.Resume()
        g.waking = CreateObject("roTimespan")
    else if g.playing
        g.player.Pause()
        g.paused = true
        g.waking = invalid
    end if
end sub

sub LiveAgain(g as Object)
    g.ended = false
    g.player.Stop()
    g.append({ touched: false, lostB: -9, lostAt: invalid, slope: 0.0, padL: LiveSpot(g, 0), padR: LiveSpot(g, 2), t: -1.0, b: -1, base: 0.0, playing: false, line: 0, cut: 0, scene: -1, frames: 0, late: 0, workSum: 0.0, most: 0, taps: 0, good: 0, offs: [], me: 0, you: 0, nextCall: 0, wordsB: -1, flight: [], shout: invalid, report: invalid, threads: [], paint: invalid, best: 0, scanned: 0, logs: [], stats: [], msg: invalid, trail: invalid, extra: 0, paused: false, waking: invalid, askSpan: invalid, smash: -9, hitB: -1, up: false, down: false, noSound: false, startedAt: invalid, lateMs: 1500 \ g.hz, lag: 0.0, turn: 0.0, worst: 0, mostExtra: 0, clockOff: invalid })
    LiveTidy(g)
    for i = 0 to 14
        g.want[i] = ["", 0]
    end for
    for each f in g.air
        f[4] = 9.0
    end for
    LiveChoose(g)
    if not g.on then return
    LiveClockReady(g)
    ' no film the first time? Maybe now
    if g.film.count() < g.song.shots and g.filmAsks.count() = 0
        g.filmTries = 0
        LiveAskFilm(g, g.sheets.count())
    end if
    LiveStart(g)
end sub

' How close was that press to the beat?
sub LiveTap(g as Object)
    if not g.playing or g.paused then return
    t = g.t
    if g.o.capture = invalid then t = g.base + g.clock.TotalMilliseconds() / 1000.0
    off = 9.0
    near = -1
    for i = LiveMax(0, g.b - 1) to LiveMin(g.song.beats.count() - 1, g.b + 2)
        d = t - g.song.beats[i]
        if Abs(d) < Abs(off)
            off = d
            near = i
        end if
    end for
    ms = Cint(off * 1000)
    g.taps = g.taps + 1
    g.offs.push(ms)
    txt = "a little early"
    if ms > 0 then txt = "a little late"
    if Abs(ms) <= 70 then txt = "YES!"
    if Abs(ms) <= 30 then txt = "GOOD DOG!"
    if Abs(ms) <= 70
        g.good = g.good + 1
        ' on the beat, and the ball is on your paddle: a smash
        if near >= 0 and g.t < g.together and near <> g.lostB and near mod (2 * LiveEvery(g, near)) = 0 and Abs(g.padL - LiveSpot(g, near)) <= 62
            g.smash = near
            txt = "SMASH!"
        end if
    end if
    sign = "  "
    if ms > 0 then sign = "  +"
    LiveNote(g, txt, sign + ms.ToStr() + " ms")
    LiveBend(g, ms)
    LiveBurst(g, 300 + Rnd(680), 420, 9)
end sub

sub LiveAsk(g as Object, i as Integer)
    if g.o.quiet <> invalid then return
    for each id in g.calls
        if g.calls[id].to = i then return ' still waiting for the last answer
    end for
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
    if not x.AsyncGetToFile(file)
        LiveLog(g, "< no answer", 4)
        g.calls.Delete(id)
    end if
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
    apart# = g.askAt + ms / 2000# - nist#
    if Abs(apart#) > 1000000 ' "not now", or this Roku doesn't know the time yet
        g.askSpan = invalid
        return
    end if
    off = Cint(apart# * 1000#)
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
        lines = []
        g.report.push(LiveFit(tr("{0} drew all of that itself, live.").Replace("{0}", g.model), 760))
        lines.push(tr("{0} pictures, {1} late").Replace("{0}", g.frames.ToStr()).Replace("{1}", g.late.ToStr()))
        if g.play
            won = tr("A draw!")
            if g.me > g.you then won = tr("You win!")
            if g.me < g.you then won = tr("½ wins!")
            lines.push(won + "   62  " + g.me.ToStr() + " - " + g.you.ToStr() + "  ½")
            lines.push(tr("On the beat") + ": " + g.good.ToStr() + " / " + g.taps.ToStr())
        end if
        if g.limit > 0 then lines.push(tr("Its limit: {0} marigolds at once").Replace("{0}", g.limit.ToStr()))
        if g.limit = 0 then lines.push(tr("{0} marigolds at once, and it wanted more").Replace("{0}", g.many.ToStr()))
        if g.best > 0 then lines.push(tr("Fastest answer from our servers: {0} ms").Replace("{0}", g.best.ToStr()))
        fonts = CreateObject("roFontRegistry")
        for each txt in lines
            ' beside the painting there's less room
            if g.play
                g.report.push(LiveFit(txt, 530, 23))
            else
                g.report.push(LiveFit(txt, 760))
            end if
        end for
        if g.play then g.caption = LiveText(tr("Your game, as a painting"), fonts.GetDefaultFont(23, true, false))
        g.again = LiveText(tr("OK: play it again        Back: leave"), g.mid1)
        LiveTell(g, tr("{0} drew all of that itself, live.").Replace("{0}", g.model) + " " + lines.Join(". ") + ". " + tr("OK: play it again        Back: leave"))
    end if
    s = g.s
    LiveRain(g, 107)
    x = 640
    y = 262
    if g.play
        ' the painting on the left, the numbers on the right
        x = 934
        y = 240
        s.DrawRect(64, 40, 1152, 640, &h161616E0)
        LivePaint(g)
        s.DrawRect(77, 137, 566, 321, &hEBE61EFF)
        s.DrawObject(80, 140, g.paint)
        s.DrawObject(360 - g.caption.GetWidth() \ 2, 472, g.caption, &hEBE61EFF)
        s.DrawObject(640 - g.report[0].GetWidth() \ 2, 84, g.report[0], &hEBE61EFF)
        s.DrawObject(x - g.logoBig.GetWidth() \ 2, 130, g.logoBig)
    else
        s.DrawRect(240, 40, 800, 640, &h161616E0)
        s.DrawObject(640 - g.logoBig.GetWidth() \ 2, 70, g.logoBig)
        s.DrawObject(640 - g.report[0].GetWidth() \ 2, y, g.report[0], &hEBE61EFF)
    end if
    for i = 1 to g.report.count() - 1
        pic = g.report[i]
        s.DrawObject(x - pic.GetWidth() \ 2, y + i * 50, pic, &hEBEBEBFF)
    end for
    if LiveSettled(g) then s.DrawObject(640 - g.again.GetWidth() \ 2, 606, g.again, &h24D4E6FF)
    if LiveSettled(g) and LiveLeft(g) > 0 then LiveLine(g, s, LiveLeft(g).ToStr(), 640 + g.again.GetWidth() \ 2 + 14, 616, &h24D4E6FF)
    LiveSmallFps(g)
end sub

function LiveMax(a as Dynamic, b as Dynamic) as Dynamic
    if a > b then return a
    return b
end function

function LiveMin(a as Dynamic, b as Dynamic) as Dynamic
    if a < b then return a
    return b
end function
