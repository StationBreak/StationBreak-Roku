' Redirect measurement for the Roku transport (docs/spikes/device-checklist.md, "Redirects"). A throwaway dev channel, not the app.
' It sends GET and POST requests through roUrlTransfer, set up as src/source/platform/TaskTransfer.bs JfTransfer does (setMessagePort,
' setUrl, setHeaders, asyncGetToString / asyncPostFromString, wait on the port), to the redirect probe (tools/redirect-probe/server.py),
' and prints one line per request to the debug console (port 8085).
'
' Launch with the probe's base URL as a launch parameter, so no address is in the repo:
'   curl -d '' "http://<roku>:8060/launch/dev?base=http%3A%2F%2F<probe-host>%3A18080"
'
' The token and secret are fixed synthetic strings; the probe reports only whether they arrived. Nothing real is sent.

sub main(args as dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.setMessagePort(port)
    scene = screen.CreateScene("Scene")
    screen.show()

    base = invalid
    if type(args) = "roAssociativeArray" and args.doesExist("base")
        base = args.base
    end if
    if base = invalid or len(base) < 8
        print "PROBE usage: launch with base=http://<probe-host>:<port>"
    else
        runProbes(base)
    end if
    print "PROBE DONE"
    while true
        msg = wait(0, port)
        if type(msg) = "roSGScreenEvent" and msg.isScreenClosed()
            return
        end if
    end while
end sub

sub runProbes(base as string)
    paths = ["/echo", "/redirect/301", "/redirect/302", "/redirect/303", "/redirect/307", "/redirect/308", "/redirect-same/302", "/redirect-same/307"]
    for each p in paths
        for each method in ["GET", "POST"]
            probeOnce(method, base + p, p)
        end for
    end for
end sub

sub probeOnce(method as string, url as string, label as string)
    port = CreateObject("roMessagePort")
    xfer = CreateObject("roUrlTransfer")
    xfer.setMessagePort(port)
    xfer.setUrl(url)
    headers = {
        "Accept": "application/json"
        "Cache-Control": "no-store"
        "Authorization": "MediaBrowser Client=" + chr(34) + "probe" + chr(34) + ", Token=" + chr(34) + "synthetic-probe-token" + chr(34)
        "X-Probe": "1"
    }
    if method = "POST"
        headers["Content-Type"] = "application/json; charset=utf-8"
    end if
    xfer.setHeaders(headers)
    started = false
    if method = "POST"
        started = xfer.asyncPostFromString("{" + chr(34) + "Secret" + chr(34) + ":" + chr(34) + "synthetic-probe-secret" + chr(34) + "}")
    else
        started = xfer.asyncGetToString()
    end if
    if not started
        print "PROBE " + method + " " + label + " notstarted"
        return
    end if
    event = wait(15000, port)
    if event = invalid
        xfer.asyncCancel()
        print "PROBE " + method + " " + label + " timeout"
        return
    end if
    if type(event) <> "roUrlEvent"
        print "PROBE " + method + " " + label + " event=" + type(event)
        return
    end if
    names = []
    hdrs = event.getResponseHeaders()
    if type(hdrs) = "roAssociativeArray"
        for each k in hdrs
            names.push(k)
        end for
    end if
    target = event.getTargetIpAddress()
    targetKnown = type(target) = "String" or type(target) = "roString"
    if targetKnown
        targetKnown = len(target) > 0
    end if
    print "PROBE " + method + " " + label + " code=" + event.getResponseCode().toStr() + " failure=" + event.getFailureReason() + " headers=" + names.join(",") + " targetIp=" + targetKnown.toStr() + " body=" + left(event.getString(), 300)
end sub
