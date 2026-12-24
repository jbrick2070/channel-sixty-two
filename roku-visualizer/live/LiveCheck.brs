' Checks for the live show. They aren't part of the channel: try.mjs adds this file to a test copy.

' Presses buttons by itself. o.script holds [second, button], o.eachPicture is this function.
sub CheckKeys(g as Object)
    if g.o.since = invalid then g.o.since = CreateObject("roTimespan")
    if g.o.script.count() = 0 or g.o.since.TotalMilliseconds() < g.o.script[0][0] * 1000 then return
    k = g.o.script.shift()[1]
    LiveKey(g, k)
    print "LIVE key "; k; " at "; g.t; ": paused "; g.paused; ", taps "; g.taps; ", paddle "; g.padL; ", said "; g.msg; " "; g.more
end sub

' Draws the whole show slowly, and sends small copies of the pictures to a computer.
sub CheckPicture(g as Object)
    if g.shots = invalid
        g.shots = []
        for each k in [2, 4, 8]
            g.shots.push(CreateObject("roBitmap", { width: 1280 \ k, height: 720 \ k, alphaEnable: false }))
        end for
        g.sent = CreateObject("roByteArray")
    end if
    from = g.s
    for each b in g.shots
        b.DrawScaledObject(0, 0, 0.5, 0.5, from)
        from = b
    end for
    g.sent.Append(from.GetByteArray(0, 0, 160, 90))
    done = g.ended or (g.o.until <> invalid and g.t > g.o.until)
    if g.sent.Count() >= 57600 * 40 or done
        g.sent.WriteFile("tmp:/shots")
        x = CreateObject("roUrlTransfer")
        x.SetUrl(g.o.send)
        x.PostFromFile("tmp:/shots")
        g.sent = CreateObject("roByteArray")
        if done then g.on = false
    end if
    g.screen.DrawObject(0, 0, g.s)
    g.screen.DrawRect(0, 0, 1280, 44, &h161616FF)
    g.screen.DrawText("Flash check: drawn slowly and without music, on purpose", 64, 6, &hEBE61EFF, CreateObject("roFontRegistry").GetDefaultFont(26, true, false))
    g.screen.SwapBuffers()
end sub
