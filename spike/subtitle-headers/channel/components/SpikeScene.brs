' The base address of the spike server, filled in by build.py (a plain http://host:port, no path).
function spikeBase() as string
    return "__SPIKE_BASE__"
end function

sub init()
    m.video = m.top.findNode("video")
    m.status = m.top.findNode("status")
    m.video.observeField("state", "onState")
    m.video.observeField("availableSubtitleTracks", "onTracks")
end sub

sub onRoute()
    base = spikeBase()
    content = CreateObject("roSGNode", "ContentNode")
    ' Both headers are fake literals: not a token, nothing real. The server only notes whether each one arrived.
    headers = ["X-SB-Spike: 1", "Authorization: MediaBrowser Token=" + chr(34) + "spike-not-a-token" + chr(34)]
    if m.top.route = "hlssub"
        content.update({ url: base + "/hlssub/master.m3u8", streamFormat: "hls", HttpHeaders: headers }, true)
    else
        content.update({ url: base + "/sidecar/index.m3u8", streamFormat: "hls", HttpHeaders: headers }, true)
        content.SubtitleTracks = [{ Language: "eng", TrackName: base + "/sidecar/sub.vtt", Description: "Spike" }]
    end if
    m.status.text = "route: " + m.top.route
    m.video.content = content
    m.video.control = "play"
    m.video.setFocus(true)
end sub

sub onState()
    m.status.text = "route: " + m.top.route + "   state: " + m.video.state
end sub

sub onTracks()
    tracks = m.video.availableSubtitleTracks
    if type(tracks) = "roArray"
        m.status.text = m.status.text + "   subtitle tracks: " + tracks.count().toStr()
    end if
end sub
