sub init()
    m.video = m.top.findNode("video")
    m.answer = m.top.findNode("answer")
    m.show = ParseJson(ReadAsciiFile("pkg:/data/show.json"))
    m.lines = ParseJson(ReadAsciiFile("pkg:/data/lines.json"))
    m.watch = CreateObject("roTimespan")
    m.device = CreateObject("roDeviceInfo")
    forgetClock()
    buildBeams()
    buildFlowers()
    m.video.observeField("position", "onPosition")
    m.video.observeField("state", "onState")
    m.top.findNode("tick").observeField("fire", "onTick")
    m.top.setFocus(true)
    if m.show = invalid
        showProblem("No film yet", "Run roku-visualizer/render/parts.py on your computer," + Chr(10) + "then put this app on the Roku again.")
        m.top.findNode("scoreHelp").text = "Back: leave"
        return
    end if
    m.top.findNode("tick").control = "start"
    startShow()
end sub

sub startShow()
    m.presses = 0 : m.onBeat = 0 : m.streak = 0 : m.best = 0 : m.closest = 9999 : m.hinted = false : m.over = false : m.tested = 0 : m.testTicks = 0
    forgetClock()
    m.top.findNode("score").visible = false
    content = CreateObject("roSGNode", "ContentNode")
    content.url = m.show.url
    content.streamFormat = "mp4"
    content.title = "Channel 62 1/2"
    if m.video.hasField("enableDecoderStats") then m.video.enableDecoderStats = true
    m.video.content = content
    m.video.control = "play"
end sub

' ---- One clock. The player says where it is a few times a second; the stopwatch fills in between.
sub onPosition()
    if m.video.state <> "playing" then return
    seen = m.video.position - m.watch.TotalMilliseconds() / 1000
    m.offsets.push(seen)
    if m.offsets.count() > 9 then m.offsets.shift()
    sorted = []
    for each x in m.offsets : sorted.push(x) : end for
    sorted.sort()
    m.offset = sorted[sorted.count() \ 2]
end sub

' After a stop, a skip or a wait for the network, the old readings are wrong.
sub forgetClock()
    m.offsets = []
    m.offset = invalid
end sub

function songTime() as Float
    if m.offset = invalid or m.video.state <> "playing" then return m.video.position - m.show.pre
    return m.watch.TotalMilliseconds() / 1000 + m.offset - m.show.pre
end function

function nearestBeat(t as Float) as Float
    near = -1000.0
    for each beat in m.show.beats
        if Abs(beat - t) < Abs(near - t) then near = beat
        if beat > t + 1 then exit for
    end for
    return near
end function

' ---- The remote. Each button has one line, and that line is what you see on screen.
function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if key = "back" then return false
    if m.over
        if m.show <> invalid and (key = "OK" or key = "play") then startShow()
        return true
    end if
    t = songTime()
    if key = "OK" then throwFlowers()
    if key = "up" then sweep(0, -1)
    if key = "down" then sweep(0, 1)
    if key = "left" then sweep(-1, 0)
    if key = "right" then sweep(1, 0)
    if key = "play" then pauseOrGoOn()
    if key = "replay" then jumpTo(t - 8)
    if key = "rewind" then jumpTo(t - 8)
    if key = "fastforward" then jumpTo(t + 8)
    if key = "options" then showNumbers()
    judge(key, t)
    return true
end function

sub judge(key as String, t as Float)
    line = m.lines[LCase(key)]
    if line = invalid then return
    m.top.findNode("codeLine").uri = line
    verdict = m.top.findNode("verdict")
    lastBeat = m.show.beats[m.show.beats.count() - 1]
    playing = m.video.state = "playing" and m.offset <> invalid and t > -0.3 and t < lastBeat + 0.3
    if playing and (key = "OK" or key = "up" or key = "down" or key = "left" or key = "right")
        late = Cint((t - nearestBeat(t)) * 1000)
        m.presses = m.presses + 1
        if Abs(late) < Abs(m.closest) then m.closest = late
        if Abs(late) <= 90
            m.onBeat = m.onBeat + 1 : m.streak = m.streak + 1
            if m.streak > m.best then m.best = m.streak
            verdict.color = "0xEBE61EFF"
            verdict.text = pick(["ON THE BEAT!", "YES!", "WE LIKE YOU!", "GOOD DOG!"], m.onBeat) + "   " + signed(late) + " ms"
            if m.streak > 1 then verdict.text = verdict.text + "   " + m.streak.ToStr() + " in a row"
        else
            m.streak = 0
            verdict.color = "0xEBEBEBFF"
            if late > 0 then word = "a little late" else word = "a little early"
            verdict.text = word + "   " + signed(late) + " ms"
        end if
    else
        verdict.text = ""
    end if
    m.top.findNode("hintFade").control = "stop"
    m.top.findNode("hint").opacity = 0
    ' Fade in from where the panel is now. Starting at 0 each time would make it blink.
    m.top.findNode("answerLight").keyValue = [m.answer.opacity, 1, 1, 0]
    m.top.findNode("answerFade").control = "start"
end sub

function pick(list as Object, n as Integer) as String
    return list[n mod list.count()]
end function

function signed(n as Integer) as String
    if n > 0 then return "+" + n.ToStr()
    return n.ToStr()
end function

sub pauseOrGoOn()
    if m.video.state = "paused" then m.video.control = "resume" else m.video.control = "pause"
    forgetClock()
end sub

sub jumpTo(t as Float)
    if t < 0 then t = 0
    if t > 80
        if songTime() > 80 then return      ' the show is nearly over: let it end
        t = 80
    end if
    forgetClock()
    m.video.seek = t + m.show.pre
end sub

' ---- Light and flowers. A few pictures are made once and used again and again.
' These come on top of a film that already moves with the beat, and together they may not flash. So the light is faint,
' the marigolds are few, and there is one effect per beat at most. Every press still counts.
function tooSoon() as Boolean
    if m.effect = invalid
        m.effect = CreateObject("roTimespan")
        return false
    end if
    if m.effect.TotalMilliseconds() < 350 then return true
    m.effect.Mark()
    return false
end function

sub buildBeams()
    m.beams = [] : m.nextBeam = 0
    for i = 0 to 2
        beam = m.top.findNode("beams").createChild("Poster")
        beam.opacity = 0
        move = m.top.createChild("Animation")
        move.duration = 0.62 : move.easeFunction = "outQuad"
        slide = move.createChild("Vector2DFieldInterpolator")
        slide.key = [0, 1]
        fade = move.createChild("FloatFieldInterpolator")
        fade.key = [0, 0.1, 0.6, 1] : fade.keyValue = [0, 0.3, 0.25, 0]
        beam.id = "beam" + i.ToStr()
        slide.fieldToInterp = beam.id + ".translation"
        fade.fieldToInterp = beam.id + ".opacity"
        m.beams.push({ node: beam, move: move, slide: slide })
    end for
end sub

sub sweep(x as Integer, y as Integer)
    if tooSoon() then return
    beam = m.beams[m.nextBeam]
    m.nextBeam = (m.nextBeam + 1) mod m.beams.count()
    beam.move.control = "stop"
    if x <> 0
        beam.node.uri = "pkg:/images/beam_tall.png" : beam.node.width = 360 : beam.node.height = 1080
        if x > 0 then beam.slide.keyValue = [[-360, 0], [1920, 0]] else beam.slide.keyValue = [[1920, 0], [-360, 0]]
    else
        beam.node.uri = "pkg:/images/beam_wide.png" : beam.node.width = 1920 : beam.node.height = 300
        if y > 0 then beam.slide.keyValue = [[0, -300], [0, 1080]] else beam.slide.keyValue = [[0, 1080], [0, -300]]
    end if
    beam.move.control = "start"
end sub

sub buildFlowers()
    m.bursts = [] : m.nextBurst = 0
    for b = 0 to 2
        flowers = m.top.findNode("flowers").createChild("Group")
        flowers.id = "burst" + b.ToStr() : flowers.opacity = 0
        fly = m.top.createChild("Animation")
        fly.duration = 0.95 : fly.easeFunction = "outCubic"
        for i = 0 to 5
            angle = (i + b / 3) * 6.28318 / 6
            far = 420 + (i * 137 mod 300)
            flower = flowers.createChild("Poster")
            flower.id = "flower" + b.ToStr() + "_" + i.ToStr()
            flower.uri = "pkg:/images/marigold.png"
            size = 84 + (i * 53 mod 72)
            flower.width = size : flower.height = size : flower.scaleRotateCenter = [size / 2, size / 2]
            path = fly.createChild("Vector2DFieldInterpolator")
            path.key = [0, 1]
            x = Cos(angle) * far * 1.5 : y = Sin(angle) * far
            path.keyValue = [[960 - size / 2 + x / 2, 480 - size / 2 + y / 2], [960 - size / 2 + x, 480 - size / 2 + y]]
            path.fieldToInterp = flower.id + ".translation"
            spin = fly.createChild("FloatFieldInterpolator")
            spin.key = [0, 1] : spin.keyValue = [0, 3 - (i mod 3) * 3] : spin.fieldToInterp = flower.id + ".rotation"
        end for
        fade = fly.createChild("FloatFieldInterpolator")
        fade.key = [0, 0.02, 0.6, 1] : fade.keyValue = [0, 1, 1, 0] : fade.fieldToInterp = flowers.id + ".opacity"
        m.bursts.push(fly)
    end for
end sub

sub throwFlowers()
    if tooSoon() then return
    m.bursts[m.nextBurst].control = "stop"
    m.bursts[m.nextBurst].control = "start"
    m.nextBurst = (m.nextBurst + 1) mod m.bursts.count()
end sub

' ---- Real numbers from this Roku.
sub showNumbers()
    numbers = m.top.findNode("numbers")
    if numbers.opacity > 0 then numbers.opacity = 0 else numbers.opacity = 1
    writeNumbers()
end sub

function pictures() as Object
    if m.video.hasField("decoderStats") and m.video.decoderStats <> invalid then return m.video.decoderStats
    return {}
end function

sub writeNumbers()
    stats = pictures() : lines = []
    lines.push(m.device.GetModelDisplayName() + "  " + m.device.GetModel())
    if stats.renderCount <> invalid then lines.push(stats.renderCount.ToStr() + " pictures shown, " + stats.frameDropCount.ToStr() + " missed")
    if m.top.freeMemory > 0 then lines.push((m.top.freeMemory \ 1024).ToStr() + " MB of memory free")
    lines.push("song at " + (Int(songTime() * 10) / 10).ToStr() + " s, " + m.show.beats.count().ToStr() + " beats")
    lines.push(m.presses.ToStr() + " presses, " + m.onBeat.ToStr() + " on the beat")
    text = ""
    for each line in lines : text = text + line + Chr(10) : end for
    m.top.findNode("numbersText").text = text
end sub

sub onTick()
    t = songTime()
    if m.top.findNode("numbers").opacity > 0 then writeNumbers()
    if not m.hinted and t > 3.4 and t < 6 and m.presses = 0
        m.hinted = true
        m.top.findNode("hintFade").control = "start"
    end if
    if m.show.test = true then selfTest(t)
    if m.show.testButtons = true then buttonTest(t)
end sub

sub onState()
    if m.show.test = true then print "SHOW state "; m.video.state; " "; m.video.errorMsg
    forgetClock()
    if m.video.state = "finished" then showScore()
    if m.video.state = "error" then showProblem("The film didn't load", m.video.errorMsg + Chr(10) + "Check that this Roku is online, then press OK to try again.")
end sub

sub showProblem(title as String, text as String)
    m.over = true
    m.top.findNode("scoreTitle").text = title
    m.top.findNode("scoreText").text = text
    m.top.findNode("score").visible = true
end sub

sub showScore()
    m.over = true
    m.top.findNode("numbers").opacity = 0
    title = "WE LIKE YOU!" : text = ""
    if m.presses = 0
        text = "Next time, press the buttons on the beat." + Chr(10) + "OK throws marigolds. The arrows sweep light."
    else
        percent = Cint(100 * m.onBeat / m.presses)
        if percent >= 80 then title = "YOU ARE THE DRUMMER!"
        text = m.onBeat.ToStr() + " of " + m.presses.ToStr() + " presses on the beat. Longest run: " + m.best.ToStr() + ". Closest: " + signed(m.closest) + " ms."
    end if
    stats = pictures()
    if stats.renderCount <> invalid then text = text + Chr(10) + "This little box showed " + stats.renderCount.ToStr() + " pictures and missed " + stats.frameDropCount.ToStr() + "."
    m.top.findNode("scoreTitle").text = title
    m.top.findNode("scoreText").text = text
    m.top.findNode("score").visible = true
    if m.show.test = true then print "SHOW score "; title; " | "; text
end sub

' ---- Only in test builds: presses the buttons by itself and reports real numbers.
sub selfTest(t as Float)
    plan = [[5.0, "OK"], [9.2, "right"], [14.4, "up"], [20.0, "options"], [24.0, "options"], [27.1, "OK"], [40.0, "left"], [47.9, "down"], [60.0, "OK"]]
    if m.tested < plan.count()
        if t >= plan[m.tested][0]
            key = plan[m.tested][1]
            m.tested = m.tested + 1
            onKeyEvent(key, true)
            print "SHOW press "; key; " at "; t; " -> "; m.top.findNode("verdict").text
        end if
    end if
    m.testTicks = m.testTicks + 1
    if m.testTicks mod 10 = 0
        spread = 0
        if m.offsets.count() > 1
            low = m.offsets[0] : high = low
            for each x in m.offsets
                if x < low then low = x
                if x > high then high = x
            end for
            spread = high - low
        end if
        print "SHOW t="; t; " state="; m.video.state; " stats="; FormatJson(pictures()); " free="; m.top.freeMemory; " clock spread="; spread
    end if
end sub

' Only in test builds: pause, go on, skip, reach the end, play again. Counted in half seconds.
sub buttonTest(t as Float)
    if m.steps = invalid then m.steps = 0
    m.steps = m.steps + 1
    plan = { "8": "play", "14": "play", "20": "fastforward", "28": "rewind", "36": "end", "62": "OK", "63": "OK" }
    key = plan[m.steps.ToStr()]
    if key = "end" then jumpTo(79) else if key <> invalid then onKeyEvent(key, true)
    if m.steps = 17 or m.steps = 44
        before = m.nextBeam : presses = m.presses
        for i = 1 to 9 : onKeyEvent("right", true) : end for
        print "SHOW nine fast presses: light sweeps started="; (m.nextBeam - before + 3) mod 3; " presses counted="; m.presses - presses
    end if
    if key <> invalid or m.steps mod 4 = 0 then print "SHOW step "; m.steps; " "; key; " t="; t; " state="; m.video.state; " over="; m.over
end sub
