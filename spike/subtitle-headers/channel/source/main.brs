' Spike only (never merged): does a SubtitleTracks download, or an HLS subtitle rendition, carry the content's HttpHeaders?
' Launch args: route=sidecar (default) or route=hlssub. The server address is set when the zip is built (build.py). No credential is
' involved: the Authorization value is a fake literal, and nothing here is logged except what the spike server counts.
sub Main(args as dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.setMessagePort(port)
    scene = screen.CreateScene("SpikeScene")
    screen.show()
    route = "sidecar"
    if type(args) = "roAssociativeArray"
        if args.route = "hlssub"
            route = "hlssub"
        end if
    end if
    scene.route = route
    while true
        msg = wait(0, port)
        if type(msg) = "roSGScreenEvent"
            if msg.isScreenClosed()
                return
            end if
        end if
    end while
end sub
