' The channel's opening. Your Roku draws it by itself, for about seven seconds, while the song plays.
' Any button skips it. It uses the letters, the flowers and the panels of LiveShow.brs.

' Everybody sees it twice, and then never again. It isn't for people who turned off auto-play, who have the
' screen read to them, or who opened one video from outside the channel.
' For tests: /launch/dev?opening=1 shows it again and starts the count anew.
function OpeningWanted(args as Dynamic) as Boolean
    again = false
    if type(args) = "roAssociativeArray"
        if args.contentId <> invalid and args.contentId.ToStr() <> "" then return false
        again = (args.opening <> invalid)
    end if
    info = CreateObject("roDeviceInfo")
    if FindMemberFunction(info, "IsAutoplayEnabled") <> invalid and not info.IsAutoplayEnabled() then return false
    if FindMemberFunction(info, "IsAudioGuideEnabled") <> invalid and info.IsAudioGuideEnabled() then return false
    memory = CreateObject("roRegistrySection", "Channel62Opening")
    seen = 0
    if memory.Exists("seen") and not again then seen = Val(memory.Read("seen"), 10)
    if seen >= 2 then return false
    ' counted before it starts: if anything goes wrong, it can't happen at every start
    if not again then seen = seen + 1
    memory.Write("seen", seen.ToStr())
    memory.Flush()
    return true
end function

' Like LiveShow, this must not touch the channel's own screen, which waits underneath.
function LiveOpening(o as Object) as Object
    life = CreateObject("roTimespan")
    upTime = CreateObject("roAppManager").GetUptime() ' since the viewer opened the channel
    o.sound = "pkg:/media/opening.m4a"
    o.anyKeyEnds = true
    g = LiveSetup(o)
    if not g.on then return { started: false, held: [] }
    g.logoBig = CreateObject("roBitmap", "pkg:/images/play/logo.png")
    g.screen.Clear(&h161616FF)
    LiveFlip(g)
    if o.capture = invalid
        g.player.Play()
    else
        g.playing = true
        g.t = 0.0
    end if
    OpeningLoad(g)
    ready = life.TotalMilliseconds()
    g.whole.Mark()
    while g.on
        LiveListen(g)
        if g.on then OpeningPicture(g)
        ' whatever happens, home is there within 15 seconds of the start (Roku's rule)
        if g.t > g.song.length or (o.capture = invalid and (life.TotalMilliseconds() > 9500 or upTime.TotalMilliseconds() > 12500)) then g.on = false
    end while
    g.player.Stop()
    LiveTidy(g)
    ' the marigold is where the menu has it: it stays, and the menu comes to it
    g.screen.Clear(&h161616FF)
    g.screen.DrawScaledObject(680, 80, 0.39, 0.39, g.f72[0])
    g.screen.SwapBuffers()
    print "LIVE opening on "; g.model; ": ready after "; ready; " ms, "; g.frames; " pictures, late "; g.late; ", worst "; g.worst; " ms, ended at "; g.t; ", whole "; life.TotalMilliseconds(); " ms, since launch "; upTime.TotalMilliseconds(); " ms"
    g.screen = invalid
    return { started: true, held: g.held, frames: g.frames, late: g.late }
end function

sub OpeningLoad(g as Object)
    g.song = ParseJson(ReadAsciiFile("pkg:/data/live/opening.json"))
    ' the sound may start at any moment, and the show's clock with it: LiveListen looks after every step
    LiveLoadPictures(g) : LiveListen(g)
    LiveMakeFall(g, LiveMakePage(g, "opening")) : LiveListen(g)
    LiveMakeLines(g) : LiveListen(g)
    LiveLoadTables(g) : LiveListen(g)
    ' the readings on the left end at 604
    g.title = [LiveFit(tr("{0} is drawing this, live").Replace("{0}", g.model), 590)]
    g.skip = LiveText(tr("Press any button to skip"), CreateObject("roFontRegistry").GetDefaultFont(22, true, false))
    LiveStats(g)
    g.scene = 0
    g.landed = false
    g.round = 5
    g.slide = 1.0
    g.many = 0
    g.asked = false
    g.lastB = -1
end sub

sub OpeningPicture(g as Object)
    g.work1.Mark()
    g.shown = g.n
    g.n = 0
    LiveTime(g)
    LivePower(g)
    LiveNumbers(g)
    g.s.Clear(&h161616FF)
    OpeningFrame(g)
    ms = g.work1.TotalMilliseconds()
    LiveFlip(g)
    all = g.whole.TotalMilliseconds()
    g.whole.Mark()
    LiveCount(g, ms, all)
end sub

'@show opening
' You are looking at this code run.
' No film: 60 times a second, your Roku
' draws all of this again.
sub OpeningFrame(g)
    LiveRain(g, g.extra \ 2)
    if g.b > g.lastB
        ' a beat: more marigolds
        g.lastB = g.b
        g.many = LiveMin(176, g.many + 16) : LiveRan(g, 50)
    end if
    if not g.asked and g.t > 0.2
        g.asked = true
        LiveAsk(g, 0) : LiveRan(g, 51)
    end if
    OpeningRing(g)
    if g.t > g.song.landing
        OpeningLogo(g) : LiveRan(g, 52)
    end if
    away = g.t - g.song.landing - 0.3
    OpeningPanels(g)
    LiveSing(g)
    LiveTop(g)
    LiveAir(g) : LiveRan(g, 53)
    if away > 0 then OpeningEscape(g, away)
end sub

' One marigold escapes. It flies to the menu
' and waits there, on top of the big box.
sub OpeningEscape(g, away)
    q = LiveMin(1, away * 1.6)
    q = q * q * (3 - 2 * q)
    z = 1.4 - 1.01 * q
    x = 640 + 54 * q
    y = 250 - 156 * q - 200 * q * (1 - q)
    turn = Int(q * 16) and 7 : LiveRan(g, 56)
    r = 36 * z
    g.s.DrawScaledObject(x - r, y - r, z, z, g.f72[turn])
end sub

' Marigolds and friends fly around the logo.
sub OpeningRing(g)
    ' the logo lands: they make room for it
    out = LiveMax(0, g.t - g.song.landing)
    if out > 0.33 then return
    wide = 0.5 + 0.15 * out
    tone = &hFFFFFF00 + Int(255 - 770 * out)
    ' three speeds. Faster than this, it flickers
    t = g.t - out
    turn = [Int(t * 16), Int(t * 24), Int(t * 32)]
    for i = 0 to g.many - 1
        a = (i * 61 + turn[i mod 3]) and 1023
        r = wide * g.rad[i and 255]
        x = 673 + g.cs[a] * r
        y = 286 + g.sn[a] * r * 0.62
        pic = g.f40
        if i mod 3 = 0 then pic = g.toys[i \ 3 mod 5]
        g.s.DrawObject(x, y, pic[(i + turn[0] \ 4) and 7], tone)
    end for
    g.n = g.n + g.many : LiveRan(g, 54)
end sub

' "Sixty-Two!" The logo lands.
sub OpeningLogo(g)
    if not g.landed
        g.landed = true
        LiveBurst(g, 230, 330, 7) : LiveRan(g, 55)
        LiveBurst(g, 1050, 330, 7)
    end if
    q = LiveMin(1, (g.t - g.song.landing) * 6)
    z = 1.4 - 0.2 * q + 0.02 * g.kick
    x = 640 - g.logoBig.GetWidth() * z / 2
    y = 310 - g.logoBig.GetHeight() * z / 2
    g.s.DrawScaledObject(x, y, z, z, g.logoBig)
end sub
'@end

' The code and the readings slide in on the first beats, and away when the logo lands.
sub OpeningPanels(g as Object)
    goal = 0.0
    if g.t < 0.1 or g.t > g.song.landing - 0.25 then goal = 1.0
    g.slide = g.slide + (goal - g.slide) * LiveMin(1.0, g.dt * 9)
    if g.slide < 0.985
        LiveCode(g, "opening", Int(g.slide * 460))
        LiveGauges(g, Int(g.slide * 460))
    end if
    g.s.DrawObject(1216 - g.skip.GetWidth(), 660, g.skip, &hB4B4B4FF)
    g.n = g.n + 1
end sub
