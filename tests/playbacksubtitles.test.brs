' Headless tests of source/playback/PlaybackSubtitles.bs: which streams of a source become ContentNode.SubtitleTracks entries and what an entry holds.
' The URL itself is JfSubtitleUrl's (tested in jfrequests.test.brs and jfitems.test.brs). Synthetic ids and a made-up host only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function streamOf(codec as string, delivery as dynamic, index as dynamic, language as dynamic) as object
    return { kind: "SUBTITLE", index: index, codec: codec, language: language, delivery: delivery, isExternal: false, isDefault: false, isForced: false }
end function

function forcedOf(codec as string, delivery as dynamic, index as dynamic, language as dynamic) as object
    stream = streamOf(codec, delivery, index, language)
    stream.isForced = true
    return stream
end function

function vtt(address as object, item as string, index as integer) as string
    return JfStreamUrl(address, ["Videos", item, "src1", "Subtitles", JfDigits(index), "0", "Stream.vtt"], [])
end function

sub main()
    m.total = 0
    m.failed = 0
    address = JfServerAddress("https", "media.example.com", 8920, "/jf", false).value
    item = "aaaaaaaabbbbbbbbccccccccdddddddd"
    ' --- which streams get a track
    one = { id: "src1", defaultSubtitleIndex: invalid, streams: [streamOf("subrip", "SEPARATE", 3, "eng")] }
    tracks = PlaybackSubtitleTracks(address, item, one)
    check("a separate text subtitle becomes a track", tracks.count() = 1)
    check("its TrackName is JfSubtitleUrl's sidecar url", tracks[0].TrackName = vtt(address, item, 3))
    check("and that url is this literal path", tracks[0].TrackName = "https://media.example.com:8920/jf/Videos/aaaaaaaabbbbbbbbccccccccdddddddd/src1/Subtitles/3/0/Stream.vtt")
    check("its Language is the 3-letter code", tracks[0].Language = "eng")
    check("its Description is the code", tracks[0].Description = "eng")
    check("a track holds only those three fields", tracks[0].count() = 3)
    embedded = { id: "src1", defaultSubtitleIndex: invalid, streams: [streamOf("subrip", "IN_STREAM", 2, "eng")] }
    check("an embedded text subtitle becomes a sidecar track (HLS carries none)", PlaybackSubtitleTracks(address, item, embedded).count() = 1)
    check("and its url is the same sidecar shape", PlaybackSubtitleTracks(address, item, embedded)[0].TrackName = vtt(address, item, 2))
    check("a picture subtitle gets no track", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [streamOf("pgssub", "SEPARATE", 3, "eng")] }).count() = 0)
    check("a picture subtitle that is embedded gets no track", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [streamOf("pgssub", "IN_STREAM", 3, "eng")] }).count() = 0)
    check("a burned-in subtitle gets no track", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [streamOf("subrip", "BURNED_IN", 3, "eng")] }).count() = 0)
    check("no delivery gets no track", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [streamOf("subrip", "NONE", 3, "eng")] }).count() = 0)
    check("an unknown delivery gets no track", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [streamOf("subrip", invalid, 3, "eng")] }).count() = 0)
    audio = streamOf("subrip", "SEPARATE", 3, "eng")
    audio.kind = "AUDIO"
    check("an audio stream gets no track", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [audio] }).count() = 0)
    ' --- every eligible stream is offered, the default first
    many = { id: "src1", defaultSubtitleIndex: 5, streams: [{ kind: "AUDIO", index: 1 }, streamOf("subrip", "SEPARATE", 3, "eng"), streamOf("pgssub", "SEPARATE", 4, "eng"), streamOf("ass", "IN_STREAM", 5, "fra"), streamOf("vtt", "SEPARATE", 6, "deu")] }
    list = PlaybackSubtitleTracks(address, item, many)
    check("every eligible text stream is offered (the picture one is not)", list.count() = 3)
    check("the default comes first", list[0].TrackName = vtt(address, item, 5) and list[0].Language = "fra")
    check("the rest follow in the server's order", list[1].TrackName = vtt(address, item, 3) and list[2].TrackName = vtt(address, item, 6))
    check("with no default they stay in the server's order", PlaybackSubtitleTracks(address, item, { id: "src1", defaultSubtitleIndex: invalid, streams: many.streams })[0].TrackName = vtt(address, item, 3))
    check("a default that is not among the streams changes nothing", PlaybackSubtitleTracks(address, item, { id: "src1", defaultSubtitleIndex: 99, streams: many.streams })[0].TrackName = vtt(address, item, 3))
    check("a default that is a picture stream changes nothing", PlaybackSubtitleTracks(address, item, { id: "src1", defaultSubtitleIndex: 4, streams: many.streams })[0].TrackName = vtt(address, item, 3))
    ' --- forced tracks come last and are labelled; a forced default does not come first
    withForced = { id: "src1", defaultSubtitleIndex: 4, streams: [streamOf("subrip", "SEPARATE", 3, "eng"), forcedOf("subrip", "SEPARATE", 4, "eng"), streamOf("ass", "SEPARATE", 5, "eng")] }
    ordered = PlaybackSubtitleTracks(address, item, withForced)
    check("all three are offered", ordered.count() = 3)
    check("full tracks come first, in the server's order", ordered[0].TrackName = vtt(address, item, 3) and ordered[1].TrackName = vtt(address, item, 5))
    check("a forced default does not come first: it is last", ordered[2].TrackName = vtt(address, item, 4))
    check("a forced track is labelled by a fixed string", ordered[2].Description = "eng (forced)" and ordered[0].Description = "eng")
    forcedOnly = PlaybackSubtitleTracks(address, item, { id: "src1", defaultSubtitleIndex: invalid, streams: [forcedOf("subrip", "IN_STREAM", 7, "en-US")] })
    check("an unknown-language forced track is labelled Subtitles (forced)", forcedOnly[0].Description = "Subtitles (forced)" and forcedOnly[0].Language = "und")
    ' The next two record the rule a device enforces (a type mismatch there is a crash); brs does not raise on them, so they do not prove the guard.
    check("a non-boolean isForced is not forced", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [{ kind: "SUBTITLE", index: 3, codec: "srt", language: "eng", delivery: "SEPARATE", isForced: "yes" }] })[0].Description = "eng")
    check("a non-text delivery is refused without an error", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [{ kind: "SUBTITLE", index: 3, codec: "srt", language: "eng", delivery: 5, isForced: false }] }).count() = 0)
    check("a non-text kind is refused without an error", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [{ kind: 5, index: 3, codec: "srt", language: "eng", delivery: "SEPARATE", isForced: false }] }).count() = 0)
    ' --- boxed values (a device boxes what it reads out of arrays and associative arrays)
    boxedStream = streamOf("subrip", "SEPARATE", box(3), box("eng"))
    boxedSource = { id: box("src1"), defaultSubtitleIndex: box(3), streams: [streamOf("ass", "SEPARATE", 2, "fra"), boxedStream] }
    boxed = PlaybackSubtitleTracks(address, item, boxedSource)
    check("a boxed index and default are read", boxed.count() = 2 and boxed[0].TrackName = vtt(address, item, 3))
    check("a boxed language is read", boxed[0].Language = "eng")
    ' --- refusals that come from the address and ids
    check("a source id that is a dot segment gives no tracks", PlaybackSubtitleTracks(address, item, { id: "..", streams: [streamOf("subrip", "SEPARATE", 3, "eng")] }).count() = 0)
    check("an item id with a slash gives no tracks", PlaybackSubtitleTracks(address, "a/b", one).count() = 0)
    check("no address gives no tracks", PlaybackSubtitleTracks(invalid, item, one).count() = 0)
    check("an index below zero gives no track", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [streamOf("subrip", "SEPARATE", -1, "eng")] }).count() = 0)
    check("no index gives no track", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [streamOf("subrip", "SEPARATE", invalid, "eng")] }).count() = 0)
    check("no source gives no tracks", PlaybackSubtitleTracks(address, item, invalid).count() = 0)
    check("streams that are not a list give no tracks", PlaybackSubtitleTracks(address, item, { id: "src1", streams: "x" }).count() = 0)
    check("a stream that is not an object is skipped", PlaybackSubtitleTracks(address, item, { id: "src1", streams: [7, invalid, streamOf("subrip", "SEPARATE", 3, "eng")] }).count() = 1)
    ' --- no credential, whatever the server said
    url = tracks[0].TrackName
    credentialFree = instr(1, url, "?") = 0 and instr(1, url, "@") = 0
    for each word in ["api_key", "ApiKey", "Token", "token", "Authorization"]
        if instr(1, url, word) > 0
            credentialFree = false
        end if
    end for
    check("the url carries no credential", credentialFree)
    ' --- the language
    check("a 3-letter code is kept", PlaybackSubtitleLanguage("eng") = "eng")
    check("a code is lower-cased", PlaybackSubtitleLanguage("ENG") = "eng")
    check("a 2-letter code is und (the platform wants ISO 639-2)", PlaybackSubtitleLanguage("en") = "und")
    check("a region tag is und", PlaybackSubtitleLanguage("en-US") = "und")
    check("a long word is und", PlaybackSubtitleLanguage("english") = "und")
    check("digits are und", PlaybackSubtitleLanguage("e1a") = "und")
    check("no language is und", PlaybackSubtitleLanguage(invalid) = "und")
    check("an empty language is und", PlaybackSubtitleLanguage("") = "und")
    und = PlaybackSubtitleTracks(address, item, { id: "src1", streams: [streamOf("subrip", "SEPARATE", 3, "en-US")] })
    check("an unknown language gives Language und and Description Subtitles", und[0].Language = "und" and und[0].Description = "Subtitles")
    testAddress()
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub


' The address built from a session's base URL names the same origin and path as PlaybackBaseUrl, which the master URL is built from.
sub testAddress()
    bases = ["https://media.example.com:8920/jf", "http://192.168.1.20:8096", "https://media.example.com", "https://media.example.com:8920/a/b", "http://[fd00::1]:8096", "http://media.local"]
    for each base in bases
        address = PlaybackSubtitleAddress(base)
        check("an address is built from " + base, address <> invalid)
        if address <> invalid
            check("and it names the same base as PlaybackBaseUrl for " + base, JfAddressBaseUrl(address) = PlaybackBaseUrl(base).url)
        end if
    end for
    check("a base URL with a trailing slash names the same base", JfAddressBaseUrl(PlaybackSubtitleAddress("https://media.example.com/")) = PlaybackBaseUrl("https://media.example.com/").url)
    check("a default https port is filled in", PlaybackSubtitleAddress("https://media.example.com").port = 443)
    check("a default http port is filled in", PlaybackSubtitleAddress("http://media.local").port = 80)
    check("text that is not a base URL gives no address", PlaybackSubtitleAddress("not a url") = invalid and PlaybackSubtitleAddress("") = invalid and PlaybackSubtitleAddress(invalid) = invalid and PlaybackSubtitleAddress(5) = invalid)
    check("a sidecar url built on that address starts with the master's base", instr(1, JfStreamUrl(PlaybackSubtitleAddress("https://media.example.com:8920/jf"), ["Videos", "x"], []), PlaybackBaseUrl("https://media.example.com:8920/jf").url) = 1)
end sub
