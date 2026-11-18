' Headless tests of source/playback/PlaybackSubtitles.bs: the sidecar WebVTT URL (a port of HlsUrls.subtitle and SubtitleUrlTest.kt) and
' the SubtitleTracks entry built from a parsed source. Synthetic ids and a made-up host only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function streamOf(codec as string, delivery as dynamic, index as integer) as object
    return { kind: "SUBTITLE", index: index, codec: codec, language: "eng", delivery: delivery, isExternal: false, isDefault: false, isForced: false }
end function

sub main()
    m.total = 0
    m.failed = 0
    base = "http://192.168.1.20:8096"
    item = "0123456789abcdef0123456789abcdef"
    source = { id: "src1", defaultSubtitleIndex: 3, streams: [] }
    ' --- PlaybackSubtitleUrl (the reference's SubtitleUrlTest.kt)
    check("a separate text stream gets a vtt url", PlaybackSubtitleUrl(base, item, source, streamOf("subrip", "SEPARATE", 3)) = base + "/Videos/" + item + "/src1/Subtitles/3/0/Stream.vtt")
    check("ass is a text codec too, under a subpath", PlaybackSubtitleUrl(base + "/media/jf", item, source, streamOf("ass", "SEPARATE", 3)) = base + "/media/jf/Videos/" + item + "/src1/Subtitles/3/0/Stream.vtt")
    url = PlaybackSubtitleUrl(base, item, source, streamOf("subrip", "SEPARATE", 3))
    check("the url has no query", instr(1, url, "?") = 0)
    check("the url has no user-info", instr(1, url, "@") = 0)
    credentialFree = true
    for each word in ["api_key", "ApiKey", "Token", "token", "Authorization"]
        if instr(1, url, word) > 0
            credentialFree = false
        end if
    end for
    check("the url carries no credential", credentialFree)
    check("an image subtitle gets none", PlaybackSubtitleUrl(base, item, source, streamOf("pgssub", "SEPARATE", 3)) = invalid)
    check("an in-stream subtitle gets none", PlaybackSubtitleUrl(base, item, source, streamOf("subrip", "IN_STREAM", 3)) = invalid)
    check("a burned-in subtitle gets none", PlaybackSubtitleUrl(base, item, source, streamOf("subrip", "BURNED_IN", 3)) = invalid)
    check("no delivery gets none", PlaybackSubtitleUrl(base, item, source, streamOf("subrip", "NONE", 3)) = invalid)
    check("an unknown delivery gets none", PlaybackSubtitleUrl(base, item, source, streamOf("subrip", invalid, 3)) = invalid)
    notSubtitle = streamOf("subrip", "SEPARATE", 3)
    notSubtitle.kind = "AUDIO"
    check("an audio stream gets none", PlaybackSubtitleUrl(base, item, source, notSubtitle) = invalid)
    check("a dot-segment source id gets none", PlaybackSubtitleUrl(base, item, { id: "..", streams: [] }, streamOf("subrip", "SEPARATE", 3)) = invalid)
    check("a source id with a slash gets none", PlaybackSubtitleUrl(base, item, { id: "a/b", streams: [] }, streamOf("subrip", "SEPARATE", 3)) = invalid)
    check("a source id with an encoded separator gets none", PlaybackSubtitleUrl(base, item, { id: "a%2fb", streams: [] }, streamOf("subrip", "SEPARATE", 3)) = invalid)
    check("an item id that is not canonical gets none", PlaybackSubtitleUrl(base, "../x", source, streamOf("subrip", "SEPARATE", 3)) = invalid)
    check("a missing item id gets none", PlaybackSubtitleUrl(base, invalid, source, streamOf("subrip", "SEPARATE", 3)) = invalid)
    check("a base url with user-info gets none", PlaybackSubtitleUrl("http://user:pw@192.168.1.20:8096", item, source, streamOf("subrip", "SEPARATE", 3)) = invalid)
    check("a base url that is not text gets none", PlaybackSubtitleUrl(invalid, item, source, streamOf("subrip", "SEPARATE", 3)) = invalid)
    check("a negative index gets none", PlaybackSubtitleUrl(base, item, source, streamOf("subrip", "SEPARATE", -1)) = invalid)
    check("an index past the limit gets none", PlaybackSubtitleUrl(base, item, source, streamOf("subrip", "SEPARATE", 100001)) = invalid)
    noIndex = streamOf("subrip", "SEPARATE", 3)
    noIndex.index = invalid
    check("no index gets none", PlaybackSubtitleUrl(base, item, source, noIndex) = invalid)
    check("no source gets none", PlaybackSubtitleUrl(base, item, invalid, streamOf("subrip", "SEPARATE", 3)) = invalid)
    check("no stream gets none", PlaybackSubtitleUrl(base, item, source, invalid) = invalid)
    ' --- PlaybackSubtitleTracks
    full = { id: "src1", defaultSubtitleIndex: 3, streams: [{ kind: "AUDIO", index: 1 }, streamOf("pgssub", "SEPARATE", 2), streamOf("subrip", "SEPARATE", 3)] }
    tracks = PlaybackSubtitleTracks(base, item, full)
    check("the default text subtitle becomes one track", tracks.count() = 1)
    check("its TrackName is the sidecar url", tracks[0].TrackName = base + "/Videos/" + item + "/src1/Subtitles/3/0/Stream.vtt")
    check("its Language is the stream's code", tracks[0].Language = "eng")
    check("its Description is a fixed word, not server text", tracks[0].Description = "Subtitles")
    check("a track holds only those three fields", tracks[0].count() = 3)
    noDefault = { id: "src1", defaultSubtitleIndex: invalid, streams: full.streams }
    check("no default subtitle gives no track", PlaybackSubtitleTracks(base, item, noDefault).count() = 0)
    imageDefault = { id: "src1", defaultSubtitleIndex: 2, streams: full.streams }
    check("an image default gives no track", PlaybackSubtitleTracks(base, item, imageDefault).count() = 0)
    missingDefault = { id: "src1", defaultSubtitleIndex: 9, streams: full.streams }
    check("a default that is not among the streams gives no track", PlaybackSubtitleTracks(base, item, missingDefault).count() = 0)
    inStream = { id: "src1", defaultSubtitleIndex: 3, streams: [streamOf("subrip", "IN_STREAM", 3)] }
    check("an in-stream default gives no track", PlaybackSubtitleTracks(base, item, inStream).count() = 0)
    check("no source gives no track", PlaybackSubtitleTracks(base, item, invalid).count() = 0)
    check("streams that are not a list give no track", PlaybackSubtitleTracks(base, item, { id: "src1", defaultSubtitleIndex: 3, streams: "x" }).count() = 0)
    odd = { id: "src1", defaultSubtitleIndex: 3, streams: [7, invalid, streamOf("subrip", "SEPARATE", 3)] }
    check("a stream that is not an object is skipped", PlaybackSubtitleTracks(base, item, odd).count() = 1)
    ' --- the language
    check("a 2-letter code is kept", PlaybackSubtitleLanguage("en") = "en")
    check("a code is lower-cased", PlaybackSubtitleLanguage("ENG") = "eng")
    check("a region tag is not a code", PlaybackSubtitleLanguage("en-US") = "und")
    check("a long word is not a code", PlaybackSubtitleLanguage("english") = "und")
    check("digits are not a code", PlaybackSubtitleLanguage("e1") = "und")
    check("no language is und", PlaybackSubtitleLanguage(invalid) = "und")
    check("an empty language is und", PlaybackSubtitleLanguage("") = "und")
    check("a boxed language is read", PlaybackSubtitleLanguage(box("fra")) = "fra")
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
