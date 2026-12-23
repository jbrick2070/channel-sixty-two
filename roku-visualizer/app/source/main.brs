' Channel 62 1/2 code visualizer. The film is drawn in advance; everything that answers the remote is live.
sub Main(args as Dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.setMessagePort(port)
    scene = screen.CreateScene("Show")
    screen.Show()
    scene.observeField("leave", port)

    ' Real numbers for the scoreboard come from here, because only this thread may ask for memory.
    memory = CreateObject("roAppMemoryMonitor")
    while true
        msg = wait(2000, port)
        if msg = invalid
            if FindMemberFunction(memory, "GetChannelAvailableMemory") <> invalid then scene.freeMemory = memory.GetChannelAvailableMemory()
        else if type(msg) = "roSGScreenEvent"
            if msg.isScreenClosed() then return
        else if type(msg) = "roSGNodeEvent"
            screen.close()
        end if
    end while
end sub
