' Headless tests of source/playback/PlaybackInfoReduce.bs, PlaybackInfoCache.bs and PlaybackInfoSched.bs: what the captions slice keeps of a
' PlaybackInfo answer, how it is cached, and when a fetch may start. Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function item() as string
    return "aaaaaaaabbbbbbbbccccccccdddddddd"
end function

' A made-up canonical id number n (32 lower-case hex).
function idN(n as integer) as string
    return string(24, "c") + right("00000000" + stri(n).trim(), 8)
end function

function subOf(index as integer, codec as string, delivery as dynamic, language as dynamic, forced as boolean) as object
    return { kind: "SUBTITLE", index: index, codec: codec, language: language, delivery: delivery, isExternal: false, isDefault: false, isForced: forced }
end function

function answer(sources as object) as object
    return { ok: true, value: { sources: sources, playSessionId: "play-session-xyz", errorCode: invalid } }
end function

' A "subtitles" cache entry whose reduced source has `id` as its id (the cache refuses one whose id is not its key).
function reducedOf(id as dynamic) as object
    return { kind: "subtitles", source: { id: id, defaultSubtitleIndex: invalid, streams: [] }, reason: invalid }
end function

function sourceOf(id as string, defaultIndex as dynamic, streams as object) as object
    return { id: id, name: "SECRET VERSION NAME", container: "mkv", defaultSubtitleIndex: defaultIndex, streams: streams, transcodeReasons: ["VideoCodecNotSupported"] }
end function

' Starts a fetch for `id` at `nowMs` the way the scene would (a want, then Next saying start), on a private empty cache: sets the scheduler's last start.
sub beginAt(sched as object, id as string, nowMs as double)
    PlaybackSchedWant(sched, id, nowMs, true, "x")
    PlaybackSchedNext(sched, nowMs, false, PlaybackCacheNew(), "x")
end sub

sub main()
    m.total = 0
    m.failed = 0
    testReduce()
    testFlags()
    testCache()
    testSched()
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub

sub testReduce()
    streams = [{ kind: "VIDEO", index: 0 }, { kind: "AUDIO", index: 1 }, subOf(2, "subrip", "SEPARATE", "eng", false), subOf(3, "pgssub", "SEPARATE", "eng", false), subOf(4, "ass", "IN_STREAM", "FRA", true), subOf(5, "subrip", "BURNED_IN", "eng", false)]
    r = PlaybackInfoReduce(item(), answer([sourceOf(item(), 2, streams)]))
    check("a matching source with text subtitles reduces to subtitles", r.kind = "subtitles" and r.source <> invalid)
    check("the source keeps its id and default index", r.source.id = item() and r.source.defaultSubtitleIndex = 2)
    check("only the text subtitle streams are kept (separate or embedded)", r.source.streams.count() = 2)
    check("a stream keeps only kind, index, codec, language, isForced, delivery, isDefault and the four flags", r.source.streams[0].count() = 10 and r.source.streams[0].kind = "SUBTITLE" and r.source.streams[0].index = 2)
    check("a language is lower-cased", r.source.streams[1].language = "fra")
    check("a forced flag is kept", r.source.streams[1].isForced = true and r.source.streams[0].isForced = false)
    check("an embedded text stream keeps its IN_STREAM delivery", r.source.streams[1].delivery = "IN_STREAM")
    check("nothing else of the answer is kept (no name, reasons, container, play session id)", r.source.count() = 3 and not r.source.doesExist("name") and not r.source.doesExist("transcodeReasons") and not r.doesExist("playSessionId"))
    check("a reduced result carries no failure reason", r.reason = invalid)
    check("the reduced source's id is the asked id, not the answer's spelling", PlaybackInfoReduce(item(), answer([sourceOf("AAAAAAAA-BBBB-BBBB-CCCC-CCCCDDDDDDDD", invalid, streams)])).source.id = item())
    check("an asked id written with capitals and hyphens reduces the same", PlaybackInfoReduce("AAAAAAAA-BBBB-BBBB-CCCC-CCCCDDDDDDDD", answer([sourceOf(item(), invalid, streams)])).source.id = item())
    check("a delivery spelled in lower case is not a sidecar delivery (the match is exact, like JfSubtitleUrl's)", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, [subOf(2, "SubRip", "separate", "eng", false)])])).kind = "none")
    ' The next check records a device rule (JfIsTextSubtitle must not be asked about invalid: a type mismatch there is a crash); brs short-circuits, so it does not prove the guard.
    check("a subtitle stream with no codec (invalid) is not text and is dropped without an error", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, [{ kind: "SUBTITLE", index: 2, codec: invalid, language: "eng", delivery: "SEPARATE", isForced: false }, subOf(3, "srt", "SEPARATE", "eng", false)])])).source.streams.count() = 1)
    check("a source whose id is a valid segment id but not a canonical id does not match, without an error", PlaybackInfoReduce(item(), answer([sourceOf("version_one", invalid, [subOf(2, "srt", "SEPARATE", "eng", false)])])).kind = "none")
    check("a kind spelled in lower case is not a subtitle", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, [{ kind: "subtitle", index: 2, codec: "srt", language: "eng", delivery: "SEPARATE", isForced: false }])])).kind = "none")
    check("a codec is kept normalised", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, [subOf(2, " SubRip ", "SEPARATE", "eng", false)])])).source.streams[0].codec = "subrip")
    ' --- which source
    other = sourceOf("11111111222222223333333344444444", 2, streams)
    check("a source whose id is not the item id is not used", PlaybackInfoReduce(item(), answer([other])).kind = "none")
    check("the matching source is found among several", PlaybackInfoReduce(item(), answer([other, sourceOf(item(), invalid, streams)])).kind = "subtitles")
    check("a source id with capitals and hyphens still matches the canonical item id", PlaybackInfoReduce(item(), answer([sourceOf("AAAAAAAA-BBBB-BBBB-CCCC-CCCCDDDDDDDD", invalid, streams)])).kind = "subtitles")
    check("an answer with no sources is none", PlaybackInfoReduce(item(), answer([])).kind = "none")
    check("a matching source with no text subtitle is none", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, [{ kind: "AUDIO", index: 1 }, subOf(3, "pgssub", "SEPARATE", "eng", false)])])).kind = "none")
    check("a source with no streams is none", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, [])])).kind = "none")
    check("sources that are not a list are none", PlaybackInfoReduce(item(), { ok: true, value: { sources: "x" } }).kind = "none")
    check("a source that is not an object is skipped", PlaybackInfoReduce(item(), answer([7, invalid, sourceOf(item(), invalid, streams)])).kind = "subtitles")
    ' --- the default index, language, bounds
    check("a default index that is not a whole number is dropped", PlaybackInfoReduce(item(), answer([sourceOf(item(), "2", streams)])).source.defaultSubtitleIndex = invalid)
    check("a negative default index is dropped", PlaybackInfoReduce(item(), answer([sourceOf(item(), -1, streams)])).source.defaultSubtitleIndex = invalid)
    odd = [subOf(2, "subrip", "SEPARATE", "en-US", false), subOf(3, "subrip", "SEPARATE", "e1", false), subOf(4, "subrip", "SEPARATE", "x", false), subOf(5, "subrip", "SEPARATE", invalid, false), subOf(6, "subrip", "SEPARATE", chr(233) + "ng", false), subOf(7, "subrip", "SEPARATE", "en", false)]
    langs = PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, odd)])).source.streams
    check("a language that is not 2 or 3 plain letters is invalid", langs[0].language = invalid and langs[1].language = invalid and langs[2].language = invalid and langs[3].language = invalid and langs[4].language = invalid)
    check("a 2-letter code is kept", langs[5].language = "en")
    badIndex = [subOf(-1, "subrip", "SEPARATE", "eng", false), subOf(3, "subrip", "SEPARATE", "eng", false)]
    check("a stream with a negative index is dropped", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, badIndex)])).source.streams.count() = 1)
    check("a non-text delivery or kind is dropped without an error", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, [{ kind: 5, index: 3, codec: "srt", delivery: "SEPARATE" }, { kind: "SUBTITLE", index: 4, codec: "srt", delivery: 5 }, subOf(6, "srt", "SEPARATE", "eng", false)])])).source.streams.count() = 1)
    check("a non-boolean forced flag is not forced", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, [{ kind: "SUBTITLE", index: 3, codec: "srt", language: "eng", delivery: "SEPARATE", isForced: "yes" }])])).source.streams[0].isForced = false)
    many = []
    for index = 1 to 40
        many.push(subOf(index, "subrip", "SEPARATE", "eng", false))
    end for
    check("at most 32 subtitle streams are kept", PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, many)])).source.streams.count() = PlaybackInfoMaxStreams())
    ' --- failures
    expired = PlaybackInfoReduce(item(), { ok: false, reason: "SessionExpired", causes: [] })
    check("a SessionExpired answer is failed with that reason", expired.kind = "failed" and expired.reason = "SessionExpired")
    check("any other failure is failed with a fixed reason", PlaybackInfoReduce(item(), { ok: false, reason: "timeout", causes: ["a cause"] }).reason = "Failed")
    check("a failure keeps nothing else", PlaybackInfoReduce(item(), { ok: false, reason: "timeout", causes: ["a cause"] }).source = invalid)
    notSent = PlaybackInfoReduce(item(), { ok: false, reason: "NotSent", causes: [] })
    check("a not-sent outcome is its own kind and reason, not a failure", notSent.kind = "notsent" and notSent.reason = "NotSent")
    check("a SessionExpired that is not text, or an ok that is not boolean, is a plain failure", PlaybackInfoReduce(item(), { ok: false, reason: 5, causes: [] }).reason = "Failed" and PlaybackInfoReduce(item(), { ok: "yes", value: invalid }).kind = "failed")
    check("an answer that is not an object is failed", PlaybackInfoReduce(item(), invalid).kind = "failed")
    check("an asked item id that is not an id is failed", PlaybackInfoReduce(invalid, answer([sourceOf(item(), invalid, streams)])).kind = "failed")
    check("an ok answer with no value is failed", PlaybackInfoReduce(item(), { ok: true }).kind = "failed")
    check("boxed ids and strings reduce the same", PlaybackInfoReduce(box(item()), answer([sourceOf(item(), box(2), [subOf(2, "subrip", "SEPARATE", box("eng"), false)])])).kind = "subtitles")
end sub

' A stream as the parser gives it, with the title fields the flags read (and a server hearing-impaired and forced flag).
function titled(index as integer, title as dynamic, displayTitle as dynamic, forced as boolean, impaired as boolean) as object
    return { kind: "SUBTITLE", index: index, codec: "subrip", language: "eng", delivery: "SEPARATE", isExternal: false, isDefault: false, isForced: forced, title: title, displayTitle: displayTitle, isHearingImpaired: impaired }
end function

function flagsOf(stream as object) as object
    return PlaybackInfoFlagsOf(stream, PlaybackInfoFlagMatchers())
end function

' The reference's TrackFlagsTest (core/model), the same inputs and expected values, then the cases this port adds.
' Engine note: the reference's `\\b` is ICU (Unicode-aware) and PCRE's on a device is ASCII; brs runs JS RegExp, whose `\\s` also matches non-breaking and other Unicode
' spaces (a device's PCRE `\\s` is ASCII, like the reference's). They differ only next to non-ASCII characters, which the vectors do not use.
sub testFlags()
    plain = flagsOf(titled(1, "English", "English - AC3 - 5.1", false, false))
    check("a plain track has no flags", not plain.commentary and not plain.sdh and not plain.forced and not plain.description)
    noTitles = flagsOf(titled(1, invalid, invalid, false, false))
    check("a track with no titles has no flags", not noTitles.commentary and not noTitles.sdh and not noTitles.forced and not noTitles.description)
    check("commentary from the title", flagsOf(titled(1, "Director's Commentary", invalid, false, false)).commentary)
    check("commentary from the display title", flagsOf(titled(1, invalid, "English - Commentary - AC3", false, false)).commentary)
    check("sdh from its abbreviation", flagsOf(titled(1, "English SDH", invalid, false, false)).sdh)
    check("sdh from its words", flagsOf(titled(1, "English (Hearing Impaired)", invalid, false, false)).sdh)
    check("a word that merely contains the letters is not sdh", not flagsOf(titled(1, "Sdhuvan", invalid, false, false)).sdh)
    check("the server's hearing-impaired flag makes a track sdh whatever its title", flagsOf(titled(1, "English", invalid, false, true)).sdh)
    check("forced from the server's flag", flagsOf(titled(1, invalid, invalid, true, false)).forced)
    check("forced from the title", flagsOf(titled(1, "English [Forced]", invalid, false, false)).forced)
    check("audio description from the title", flagsOf(titled(1, "English Audio Description", invalid, false, false)).description)
    check("audio description from the display title", flagsOf(titled(1, invalid, "Descriptive Video Service", false, false)).description)
    ' Added here (not in the reference's test): case, hyphens, the deaf and visually-impaired words, wrong types.
    check("a hyphen is a word boundary, as in the reference: Non-Forced reads as forced", flagsOf(titled(1, "English (Non-Forced)", invalid, false, false)).forced)
    check("the matches are case-insensitive", flagsOf(titled(1, "COMMENTARY", invalid, false, false)).commentary and flagsOf(titled(1, "english sdh", invalid, false, false)).sdh)
    check("hyphenated words match", flagsOf(titled(1, "Hearing-Impaired", invalid, false, false)).sdh and flagsOf(titled(1, "Audio-Description", invalid, false, false)).description)
    check("deaf and visually impaired match", flagsOf(titled(1, "For the Deaf", invalid, false, false)).sdh and flagsOf(titled(1, "Visually Impaired", invalid, false, false)).description)
    check("a title that is not text is no title", not flagsOf(titled(1, 5, true, false, false)).commentary and not flagsOf(titled(1, 5, true, false, false)).sdh)
    check("the flags are independent", flagsOf(titled(1, "English SDH Commentary", invalid, true, false)).sdh and flagsOf(titled(1, "English SDH Commentary", invalid, true, false)).commentary and flagsOf(titled(1, "English SDH Commentary", invalid, true, false)).forced)
    ' In the reduce: only flags and isDefault cross, never the title text; a title-forced track is a forced one (so it sorts last and is marked).
    streams = [titled(2, "English SDH ZZMARK", "English - Commentary ZZMARK", false, false), titled(3, "Francais [Forced] ZZMARK", invalid, false, false)]
    streams[0].isDefault = true
    r = PlaybackInfoReduce(item(), answer([sourceOf(item(), 2, streams)]))
    kept = r.source.streams
    check("the reduce keeps the flags and the default flag", kept.count() = 2 and kept[0].sdh and kept[0].commentary and not kept[0].description and kept[0].isDefault and not kept[1].isDefault)
    check("a title-forced track is a forced track in the reduce", kept[1].isForced and not kept[0].isForced)
    check("no title text is kept anywhere in the reduced answer", instr(1, FormatJson(r), "ZZMARK") = 0 and not kept[0].doesExist("title") and not kept[0].doesExist("displayTitle"))
    ' End to end: a title-forced stream with no IsForced flag goes last and is labelled forced through PlaybackSubtitleTracks (the one device-visible change of the flags slice).
    address = JfServerAddress("https", "media.example.com", 8920, "/jf", false).value
    e2e = PlaybackInfoReduce(item(), answer([sourceOf(item(), invalid, [titled(2, "Francais [Forced]", invalid, false, false), titled(3, "English", invalid, false, false)])]))
    tracks = PlaybackSubtitleTracks(address, item(), e2e.source)
    check("a title-forced track sorts last and is marked forced", tracks.count() = 2 and tracks[0].Description = "eng" and tracks[1].Description = "eng (forced)")
    ' The matchers are compiled once per reduce and are fixed patterns: a hostile title with regex characters is just text.
    odd = flagsOf(titled(1, "(((.*)))[[[\\", "$^*+?{", false, false))
    check("a title made of pattern characters matches nothing and cannot break the match", not odd.commentary and not odd.sdh and not odd.forced and not odd.description)
end sub

sub testCache()
    cache = PlaybackCacheNew()
    fp = "https://a|dev|srv|1"
    check("an empty cache misses", PlaybackCacheLookup(cache, fp, 1000#, item()).kind = "miss")
    PlaybackCacheStore(cache, fp, 1000#, item(), reducedOf(item()))
    hit = PlaybackCacheLookup(cache, fp, 2000#, item())
    check("a stored source is a hit", hit.kind = "subtitles" and hit.source.id = item())
    PlaybackCacheStore(cache, fp, 1000#, idN(2), { kind: "none", source: invalid, reason: invalid })
    check("a none entry is a hit of kind none", PlaybackCacheLookup(cache, fp, 2000#, idN(2)).kind = "none")
    PlaybackCacheStore(cache, fp, 1000#, idN(3), { kind: "failed", source: invalid, reason: "Failed" })
    check("a failed entry is a hit of kind failed", PlaybackCacheLookup(cache, fp, 2000#, idN(3)).kind = "failed")
    ' --- the key is the canonical id
    check("the same id written with capitals and hyphens is the same key", PlaybackCacheLookup(cache, fp, 2000#, "AAAAAAAA-BBBB-BBBB-CCCC-CCCCDDDDDDDD").kind = "subtitles")
    check("an id that is not an id is a miss", PlaybackCacheLookup(cache, fp, 2000#, "a").kind = "miss" and PlaybackCacheLookup(cache, fp, 2000#, invalid).kind = "miss" and PlaybackCacheLookup(cache, fp, 2000#, 7).kind = "miss")
    ' --- lifetimes
    check("a subtitles entry is good just under 10 minutes", PlaybackCacheLookup(cache, fp, 1000# + 599999#, item()).kind = "subtitles")
    check("and expired at 10 minutes", PlaybackCacheLookup(cache, fp, 1000# + 600000#, item()).kind = "miss")
    check("a none entry has the full lifetime", PlaybackCacheLookup(cache, fp, 1000# + 599999#, idN(2)).kind = "none")
    check("a failed entry expires after a minute", PlaybackCacheLookup(cache, fp, 1000# + 59999#, idN(3)).kind = "failed" and PlaybackCacheLookup(cache, fp, 1000# + 60000#, idN(3)).kind = "miss")
    ' --- the clock
    PlaybackCacheStore(cache, fp, 5000#, idN(4), reducedOf(idN(4)))
    check("a clock that went backwards expires the entry", PlaybackCacheLookup(cache, fp, 100#, idN(4)).kind = "miss")
    check("expired entries are removed, the live one stays", not cache.entries.doesExist(idN(4)) and not cache.entries.doesExist(idN(3)) and cache.entries.count() = 1 and cache.order.count() = 1)
    ' --- bound to a session, failing closed
    cacheA = PlaybackCacheNew()
    PlaybackCacheStore(cacheA, "A", 1000#, item(), reducedOf(item()))
    check("account A stores, account B looks up: a miss", PlaybackCacheLookup(cacheA, "B", 2000#, item()).kind = "miss")
    check("and the cache is then empty, so A misses too", PlaybackCacheLookup(cacheA, "A", 2000#, item()).kind = "miss")
    PlaybackCacheStore(cacheA, "A", 1000#, item(), reducedOf(item()))
    PlaybackCacheStore(cacheA, "B", 1000#, idN(9), reducedOf(idN(9)))
    check("a store under another fingerprint empties the cache first", PlaybackCacheLookup(cacheA, "B", 2000#, item()).kind = "miss" and PlaybackCacheLookup(cacheA, "B", 2000#, idN(9)).kind = "subtitles")
    check("the cache holds only kind, source and atMs per entry", PlaybackCacheLookup(cacheA, "B", 2000#, idN(9)).count() = 2 and cacheA.entries[idN(9)].count() = 3)
    cacheD = PlaybackCacheNew()
    PlaybackCacheStore(cacheD, "A", 1000#, item(), reducedOf(item()))
    ' The next check (and the scheduler's case check) record a device rule: `=` folds case there, JfSame does not. brs's `=` is case-sensitive, so they do not prove the exact match.
    check("fingerprints that differ only in case are different sessions: a miss", PlaybackCacheLookup(cacheD, "a", 2000#, item()).kind = "miss")
    cacheE = PlaybackCacheNew()
    PlaybackCacheStore(cacheE, "A", 1000#, item(), { kind: "none", source: { id: "leftover" }, reason: invalid })
    check("a none entry holds no source whatever the caller passed", cacheE.entries[item()].source = invalid)
    PlaybackCacheStore(cacheE, "A", 1000#, idN(2), { kind: "Subtitles", source: { id: idN(2), defaultSubtitleIndex: invalid, streams: [] } })
    check("a kind in another spelling is not stored (the match is exact)", not cacheE.entries.doesExist(idN(2)))
    PlaybackCacheStore(cacheE, "A", 1000#, idN(3), { kind: "subtitles", source: { id: idN(3), name: "SECRET", container: "mkv", defaultSubtitleIndex: 4, streams: [] } })
    check("a stored source is narrowed to id, defaultSubtitleIndex and streams", cacheE.entries[idN(3)].source.count() = 3 and cacheE.entries[idN(3)].source.defaultSubtitleIndex = 4 and not cacheE.entries[idN(3)].source.doesExist("name"))
    check("a fresh cache is unbound with a text fingerprint, so the first lookup compares text with text", PlaybackCacheNew().fingerprint = "" and PlaybackCacheLookup(PlaybackCacheNew(), "A", 1000#, item()).kind = "miss")
    check("a lookup with a fingerprint that is not text is a miss and empties the cache", PlaybackCacheLookup(cacheA, invalid, 2000#, idN(9)).kind = "miss" and cacheA.entries.count() = 0)
    cacheB = PlaybackCacheNew()
    PlaybackCacheStore(cacheB, "A", 1000#, item(), reducedOf(item()))
    PlaybackCacheStore(cacheB, invalid, 1000#, idN(5), reducedOf(idN(5)))
    check("a store with no fingerprint stores nothing and empties the cache", cacheB.entries.count() = 0)
    check("so account B cannot read what a bad store left", PlaybackCacheLookup(cacheB, "B", 2000#, idN(5)).kind = "miss" and PlaybackCacheLookup(cacheB, "B", 2000#, item()).kind = "miss")
    cacheC = PlaybackCacheNew()
    PlaybackCacheStore(cacheC, "A", 1000#, item(), reducedOf(item()))
    PlaybackCacheStore(cacheC, "", 1000#, idN(6), reducedOf(idN(6)))
    check("an empty fingerprint (nobody signed in) stores nothing and empties the cache", cacheC.entries.count() = 0 and PlaybackCacheLookup(cacheC, "", 2000#, idN(6)).kind = "miss")
    check("and a fingerprint of the wrong type is refused the same way", PlaybackCacheLookup(cacheC, 5, 2000#, idN(6)).kind = "miss")
    ' --- bounds and refusals
    big = PlaybackCacheNew()
    for index = 1 to 40
        PlaybackCacheStore(big, fp, 1000# + index, idN(index), reducedOf(idN(index)))
    end for
    check("at most 32 entries are kept", big.entries.count() = PlaybackCacheMaxEntries() and big.order.count() = PlaybackCacheMaxEntries())
    check("the oldest went first", PlaybackCacheLookup(big, fp, 2000#, idN(1)).kind = "miss" and PlaybackCacheLookup(big, fp, 2000#, idN(40)).kind = "subtitles")
    PlaybackCacheStore(big, fp, 1000#, idN(40), { kind: "none", source: invalid, reason: invalid })
    check("storing an item again replaces its entry and does not grow the cache", big.entries.count() = PlaybackCacheMaxEntries() and PlaybackCacheLookup(big, fp, 2000#, idN(40)).kind = "none")
    PlaybackCacheStore(big, fp, 1000#, "AAAAAAAA-BBBB-BBBB-CCCC-CCCCDDDDDDDD", reducedOf("AAAAAAAA-BBBB-BBBB-CCCC-CCCCDDDDDDDD"))
    PlaybackCacheStore(big, fp, 1000#, item(), reducedOf(item()))
    check("two spellings of one id are one entry (no stale order entry)", big.order.count() = big.entries.count() and big.entries.count() = PlaybackCacheMaxEntries() and not big.entries.doesExist("AAAAAAAA-BBBB-BBBB-CCCC-CCCCDDDDDDDD") and big.entries.doesExist(item()))
    mism = PlaybackCacheNew()
    PlaybackCacheStore(mism, fp, 1000#, idN(1), { kind: "subtitles", source: { id: idN(2), defaultSubtitleIndex: invalid, streams: [] } })
    PlaybackCacheStore(mism, fp, 1000#, idN(1), { kind: "subtitles", source: { id: "version_one", defaultSubtitleIndex: invalid, streams: [] } })
    PlaybackCacheStore(mism, fp, 1000#, idN(1), { kind: "subtitles", source: { defaultSubtitleIndex: invalid, streams: [] } })
    check("a subtitles entry whose source id is not the key is not stored", mism.entries.count() = 0)
    PlaybackCacheStore(mism, fp, 1000#, idN(1), { kind: "subtitles", source: { id: "CCCCCCCC-CCCC-CCCC-CCCC-CCCC" + right("00000000" + "1", 8), defaultSubtitleIndex: invalid, streams: [] } })
    check("one whose id is the key in another spelling is stored", mism.entries.count() = 1)
    refused = PlaybackCacheNew()
    PlaybackCacheStore(refused, fp, 1000#, "", reducedOf(""))
    PlaybackCacheStore(refused, fp, 1000#, invalid, reducedOf(invalid))
    PlaybackCacheStore(refused, fp, 1000#, string(65, "x"), reducedOf(string(65, "x")))
    PlaybackCacheStore(refused, fp, 1000#, item(), { kind: "bogus" })
    PlaybackCacheStore(refused, fp, 1000#, item(), { kind: "subtitles", source: invalid })
    PlaybackCacheStore(refused, fp, 1000#, item(), { kind: "notsent", source: invalid, reason: "NotSent" })
    PlaybackCacheStore(refused, fp, 1000#, item(), { kind: 5 })
    PlaybackCacheStore(refused, fp, 1000#, item(), invalid)
    check("a key that is not an id, an unknown kind, a not-sent result or a subtitles entry with no source is not stored", refused.entries.count() = 0)
    PlaybackCacheClear(big)
    check("a clear empties it", big.entries.count() = 0 and big.order.count() = 0 and PlaybackCacheLookup(big, fp, 2000#, idN(40)).kind = "miss")
end sub

sub testSched()
    fp = "https://a|dev|srv|1"
    cache = PlaybackCacheNew()
    s = PlaybackSchedNew()
    check("nothing pending does nothing", PlaybackSchedNext(s, 1000#, false, cache, fp).action = "none")
    PlaybackSchedWant(s, idN(1), 1000#, false, fp)
    w = PlaybackSchedNext(s, 1050#, false, cache, fp)
    check("a landing waits out its 150 ms quiet period", w.action = "wait" and w.ms = 100#)
    n = PlaybackSchedNext(s, 1150#, false, cache, fp)
    check("then starts", n.action = "start" and n.itemId = idN(1))
    check("starting is atomic: the pending item is cleared and the start time recorded by Next itself", s.pending = invalid and s.lastStartMs = 1150#)
    check("a second ask right after a start does not start again", PlaybackSchedNext(s, 1150#, false, cache, fp).action = "none")
    PlaybackSchedWant(s, idN(1), 1160#, true, fp)
    check("even when the same item is wanted again at once, the gap holds", PlaybackSchedNext(s, 1160#, false, cache, fp).action = "wait")
    ' --- the slot and latest-wins
    PlaybackSchedWant(s, idN(2), 1200#, true, fp)
    PlaybackSchedWant(s, idN(3), 1210#, true, fp)
    check("the latest wanted item replaces the pending one", s.pending = idN(3))
    check("a busy slot says busy, and does not start", PlaybackSchedNext(s, 3000#, true, cache, fp).action = "busy")
    check("the pending item survives a busy answer", s.pending = idN(3))
    check("when the slot frees the pending item starts (gap long over)", PlaybackSchedNext(s, 3100#, false, cache, fp).action = "start")
    PlaybackSchedWant(s, "AAAAAAAA-BBBB-BBBB-CCCC-CCCCDDDDDDDD", 4200#, true, fp)
    check("an id in another spelling is the same pending key", s.pending = item())
    ' --- the item that was being fetched needs no special rule: its result is a hit
    PlaybackSchedWant(s, item(), 4300#, true, fp)
    PlaybackCacheStore(cache, fp, 4400#, item(), reducedOf(item()))
    check("the result is stored first, then the pending item is a hit and is dropped", PlaybackSchedNext(s, 5000#, false, cache, fp).action = "none" and s.pending = invalid)
    ' --- the minimum gap
    s2 = PlaybackSchedNew()
    beginAt(s2, idN(1), 10000#)
    PlaybackSchedWant(s2, idN(2), 10100#, true, fp)
    g = PlaybackSchedNext(s2, 10100#, false, cache, fp)
    check("a start less than 1 s after the last waits the rest of the gap", g.action = "wait" and g.ms = 900#)
    check("and starts when the gap is over", PlaybackSchedNext(s2, 11000#, false, cache, fp).action = "start")
    s3 = PlaybackSchedNew()
    beginAt(s3, idN(1), 10000#)
    PlaybackSchedWant(s3, idN(2), 10950#, false, fp)
    check("a late landing is held by its quiet period when that is longer than the gap's rest", PlaybackSchedNext(s3, 10950#, false, cache, fp).ms = 150#)
    s3b = PlaybackSchedNew()
    beginAt(s3b, idN(1), 10000#)
    PlaybackSchedWant(s3b, idN(2), 10100#, false, fp)
    check("and the gap's rest when that is longer than the quiet period", PlaybackSchedNext(s3b, 10100#, false, cache, fp).ms = 900#)
    ' --- the cache decides
    s4 = PlaybackSchedNew()
    PlaybackSchedWant(s4, item(), 5000#, true, fp)
    check("a pending item that is a hit is dropped, not asked", PlaybackSchedNext(s4, 5000#, false, cache, fp).action = "none" and s4.pending = invalid)
    PlaybackCacheStore(cache, fp, 5000#, idN(7), { kind: "failed", source: invalid, reason: "Failed" })
    PlaybackSchedWant(s4, idN(7), 5000#, true, fp)
    check("so is a remembered failure", PlaybackSchedNext(s4, 5000#, false, cache, fp).action = "none" and s4.pending = invalid)
    PlaybackSchedWant(s4, idN(8), 5000#, true, "other")
    check("a miss under another session's fingerprint is a miss (the cache is emptied)", PlaybackSchedNext(s4, 5000#, false, cache, "other").action = "start" and cache.entries.count() = 0)
    ' --- teardown keeps the gap
    s5 = PlaybackSchedNew()
    beginAt(s5, idN(1), 20000#)
    PlaybackSchedWant(s5, idN(2), 20100#, true, fp)
    PlaybackSchedDrop(s5)
    check("a drop clears the pending item", s5.pending = invalid and PlaybackSchedNext(s5, 20200#, false, cache, fp).action = "none")
    check("and keeps the last start time", s5.lastStartMs = 20000#)
    PlaybackSchedWant(s5, idN(3), 20300#, true, fp)
    check("the gap still holds after a drop", PlaybackSchedNext(s5, 20300#, false, cache, fp).action = "wait")
    PlaybackSchedWant(s5, idN(1), 20400#, true, fp)
    check("an item that was running before a drop is wanted again like any other (nothing stale blocks it)", PlaybackSchedNext(s5, 21100#, false, cache, fp).action = "start")
    ' --- the clock wrapped
    s6 = PlaybackSchedNew()
    beginAt(s6, idN(1), 90000#)
    PlaybackSchedWant(s6, idN(2), 50#, true, fp)
    check("a clock that went backwards waits the whole gap once", PlaybackSchedNext(s6, 50#, false, cache, fp).ms = 1000#)
    check("and then recovers: a second ask a gap later starts", PlaybackSchedNext(s6, 1050#, false, cache, fp).action = "start")
    ' --- bad input
    PlaybackSchedWant(s6, invalid, 50#, true, fp)
    PlaybackSchedWant(s6, "", 50#, true, fp)
    PlaybackSchedWant(s6, string(65, "x"), 50#, true, fp)
    PlaybackSchedWant(s6, 7, 50#, true, fp)
    check("a want that is not an id is ignored", s6.pending = invalid)
    check("a guide tune or the launch has no quiet period", s6.readyAtMs = 50#)
    ' --- no usable fingerprint: nothing starts
    s7 = PlaybackSchedNew()
    PlaybackSchedWant(s7, idN(2), 1000#, true, fp)
    check("with no fingerprint nothing starts and the pending item is dropped", PlaybackSchedNext(s7, 5000#, false, cache, "").action = "none" and s7.pending = invalid and s7.lastStartMs = invalid)
    PlaybackSchedWant(s7, idN(2), 1000#, true, fp)
    ' This records a device rule (the split `if`s keep JfSame from being asked about a non-text fingerprint); brs short-circuits, so it does not prove them.
    check("a fingerprint of the wrong type is the same", PlaybackSchedNext(s7, 5000#, false, cache, 5).action = "none")
    ' --- the clock wrapped between the want and the ask
    s8 = PlaybackSchedNew()
    PlaybackSchedWant(s8, idN(2), 4294960000#, false, fp)
    check("a clock that wrapped since the want is ready now, not 49 days away", PlaybackSchedNext(s8, 100#, false, cache, fp).action = "start")
    ' --- the fingerprint travels with the pending item
    s9 = PlaybackSchedNew()
    PlaybackSchedWant(s9, idN(2), 1000#, true, "A")
    started = PlaybackSchedNext(s9, 5000#, false, PlaybackCacheNew(), "A")
    check("the start answer carries the fingerprint it was wanted under", started.action = "start" and started.fingerprint = "A" and started.itemId = idN(2))
    PlaybackSchedWant(s9, idN(3), 1000#, true, "A")
    check("a pending item wanted under account A is dropped when asked under account B", PlaybackSchedNext(s9, 9000#, false, PlaybackCacheNew(), "B").action = "none" and s9.pending = invalid)
    PlaybackSchedWant(s9, idN(4), 1000#, true, "")
    PlaybackSchedWant(s9, idN(4), 1000#, true, invalid)
    check("a want with no usable fingerprint is ignored", s9.pending = invalid)
    PlaybackSchedWant(s9, idN(5), 1000#, true, "A")
    check("fingerprints that differ only in case are different sessions", PlaybackSchedNext(s9, 12000#, false, PlaybackCacheNew(), "a").action = "none")
    ' --- the signed 32-bit wrap (TotalMilliseconds goes negative after about 24.8 days)
    s10 = PlaybackSchedNew()
    PlaybackSchedWant(s10, idN(2), 2147483000#, false, fp)
    check("a want just before the signed wrap, asked just after it, is ready now", PlaybackSchedNext(s10, -2147483000#, false, cache, fp).action = "start")
end sub
