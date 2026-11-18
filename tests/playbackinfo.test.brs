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

function subOf(index as integer, codec as string, delivery as dynamic, language as dynamic, forced as boolean) as object
    return { kind: "SUBTITLE", index: index, codec: codec, language: language, delivery: delivery, isExternal: false, isDefault: false, isForced: forced }
end function

function answer(sources as object) as object
    return { ok: true, value: { sources: sources, playSessionId: "play-session-xyz", errorCode: invalid } }
end function

function sourceOf(id as string, defaultIndex as dynamic, streams as object) as object
    return { id: id, name: "SECRET VERSION NAME", container: "mkv", defaultSubtitleIndex: defaultIndex, streams: streams, transcodeReasons: ["VideoCodecNotSupported"] }
end function

sub main()
    m.total = 0
    m.failed = 0
    testReduce()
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
    check("a stream keeps only kind, index, codec, language, isForced and delivery", r.source.streams[0].count() = 6 and r.source.streams[0].kind = "SUBTITLE" and r.source.streams[0].index = 2)
    check("a language is lower-cased", r.source.streams[1].language = "fra")
    check("a forced flag is kept", r.source.streams[1].isForced = true and r.source.streams[0].isForced = false)
    check("an embedded text stream keeps its IN_STREAM delivery", r.source.streams[1].delivery = "IN_STREAM")
    check("nothing else of the answer is kept (no name, reasons, container, play session id)", r.source.count() = 3 and not r.source.doesExist("name") and not r.source.doesExist("transcodeReasons") and not r.doesExist("playSessionId"))
    check("a reduced result carries no failure reason", r.reason = invalid)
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
    check("an answer that is not an object is failed", PlaybackInfoReduce(item(), invalid).kind = "failed")
    check("an asked item id that is not an id is failed", PlaybackInfoReduce(invalid, answer([sourceOf(item(), invalid, streams)])).kind = "failed")
    check("an ok answer with no value is failed", PlaybackInfoReduce(item(), { ok: true }).kind = "failed")
    check("boxed ids and strings reduce the same", PlaybackInfoReduce(box(item()), answer([sourceOf(item(), box(2), [subOf(2, "subrip", "SEPARATE", box("eng"), false)])])).kind = "subtitles")
end sub

sub testCache()
    cache = PlaybackCacheNew()
    fp = "https://a|dev|srv|1"
    reduced = { kind: "subtitles", source: { id: item(), defaultSubtitleIndex: invalid, streams: [] }, reason: invalid }
    check("an empty cache misses", PlaybackCacheLookup(cache, fp, 1000#, item()).kind = "miss")
    PlaybackCacheStore(cache, fp, 1000#, item(), reduced)
    hit = PlaybackCacheLookup(cache, fp, 2000#, item())
    check("a stored source is a hit", hit.kind = "subtitles" and hit.source.id = item())
    PlaybackCacheStore(cache, fp, 1000#, "i2", { kind: "none", source: invalid, reason: invalid })
    check("a none entry is a hit of kind none", PlaybackCacheLookup(cache, fp, 2000#, "i2").kind = "none")
    PlaybackCacheStore(cache, fp, 1000#, "i3", { kind: "failed", source: invalid, reason: "Failed" })
    check("a failed entry is a hit of kind failed", PlaybackCacheLookup(cache, fp, 2000#, "i3").kind = "failed")
    ' --- lifetimes
    check("a subtitles entry is good just under 10 minutes", PlaybackCacheLookup(cache, fp, 1000# + 599999#, item()).kind = "subtitles")
    check("and expired at 10 minutes", PlaybackCacheLookup(cache, fp, 1000# + 600000#, item()).kind = "miss")
    check("a none entry has the full lifetime", PlaybackCacheLookup(cache, fp, 1000# + 599999#, "i2").kind = "none")
    check("a failed entry expires after a minute", PlaybackCacheLookup(cache, fp, 1000# + 59999#, "i3").kind = "failed" and PlaybackCacheLookup(cache, fp, 1000# + 60000#, "i3").kind = "miss")
    ' --- the clock
    PlaybackCacheStore(cache, fp, 5000#, "i4", reduced)
    check("a clock that went backwards expires the entry", PlaybackCacheLookup(cache, fp, 100#, "i4").kind = "miss")
    check("expired entries are removed, the live one stays", not cache.entries.doesExist("i4") and not cache.entries.doesExist("i3") and cache.entries.count() = 1 and cache.order.count() = 1)
    ' --- bound to a session
    cacheA = PlaybackCacheNew()
    PlaybackCacheStore(cacheA, "A", 1000#, item(), reduced)
    check("account A stores, account B looks up: a miss", PlaybackCacheLookup(cacheA, "B", 2000#, item()).kind = "miss")
    check("and the cache is then empty, so A misses too", PlaybackCacheLookup(cacheA, "A", 2000#, item()).kind = "miss")
    PlaybackCacheStore(cacheA, "A", 1000#, item(), reduced)
    PlaybackCacheStore(cacheA, "B", 1000#, "i9", reduced)
    check("a store under another fingerprint empties the cache first", PlaybackCacheLookup(cacheA, "B", 2000#, item()).kind = "miss" and PlaybackCacheLookup(cacheA, "B", 2000#, "i9").kind = "subtitles")
    ' --- bounds and refusals
    big = PlaybackCacheNew()
    for index = 1 to 40
        PlaybackCacheStore(big, fp, 1000# + index, "item" + stri(index).trim(), reduced)
    end for
    check("at most 32 entries are kept", big.entries.count() = PlaybackCacheMaxEntries() and big.order.count() = PlaybackCacheMaxEntries())
    check("the oldest went first", PlaybackCacheLookup(big, fp, 2000#, "item1").kind = "miss" and PlaybackCacheLookup(big, fp, 2000#, "item40").kind = "subtitles")
    PlaybackCacheStore(big, fp, 1000#, "item40", { kind: "none", source: invalid, reason: invalid })
    check("storing an item again replaces its entry and does not grow the cache", big.entries.count() = PlaybackCacheMaxEntries() and PlaybackCacheLookup(big, fp, 2000#, "item40").kind = "none")
    refused = PlaybackCacheNew()
    PlaybackCacheStore(refused, fp, 1000#, "", reduced)
    PlaybackCacheStore(refused, fp, 1000#, invalid, reduced)
    PlaybackCacheStore(refused, fp, 1000#, string(65, "x"), reduced)
    PlaybackCacheStore(refused, fp, 1000#, "ok", { kind: "bogus" })
    PlaybackCacheStore(refused, fp, 1000#, "ok", { kind: "subtitles", source: invalid })
    PlaybackCacheStore(refused, fp, 1000#, "ok", invalid)
    check("a key that is not an id, an unknown kind or a subtitles entry with no source is not stored", refused.entries.count() = 0)
    PlaybackCacheClear(big)
    check("a clear empties it", big.entries.count() = 0 and big.order.count() = 0 and PlaybackCacheLookup(big, fp, 2000#, "item40").kind = "miss")
    check("the cache holds only kind, source and atMs per entry", PlaybackCacheLookup(cacheA, "B", 2000#, "i9").count() = 2 and cacheA.entries["i9"].count() = 3)
    check("a fingerprint that is not text is a miss and fails closed: it empties the cache", PlaybackCacheLookup(cacheA, invalid, 2000#, "i9").kind = "miss" and cacheA.entries.count() = 0)
end sub

sub testSched()
    s = PlaybackSchedNew()
    check("nothing pending does nothing", PlaybackSchedNext(s, 1000#, false, "miss").action = "none")
    PlaybackSchedWant(s, "a", 1000#, false)
    w = PlaybackSchedNext(s, 1050#, false, "miss")
    check("a landing waits out its 150 ms quiet period", w.action = "wait" and w.ms = 100#)
    check("then starts", PlaybackSchedNext(s, 1150#, false, "miss").action = "start" and PlaybackSchedNext(s, 1150#, false, "miss").itemId = "a")
    PlaybackSchedStarted(s, "a", 1150#)
    check("starting clears the pending item", s.pending = invalid and s.running = "a")
    ' --- the slot and latest-wins
    PlaybackSchedWant(s, "b", 1200#, true)
    PlaybackSchedWant(s, "c", 1210#, true)
    check("the latest wanted item replaces the pending one", s.pending = "c")
    check("a busy slot does not start", PlaybackSchedNext(s, 3000#, true, "miss").action = "none")
    PlaybackSchedWant(s, "a", 3100#, true)
    check("the item being fetched is not asked for again", s.pending = invalid)
    PlaybackSchedWant(s, "c", 3100#, true)
    PlaybackSchedEnded(s)
    check("when the node ends the pending item starts (gap long over)", PlaybackSchedNext(s, 3100#, false, "miss").action = "start")
    ' --- the minimum gap
    s2 = PlaybackSchedNew()
    PlaybackSchedStarted(s2, "a", 10000#)
    PlaybackSchedEnded(s2)
    PlaybackSchedWant(s2, "b", 10100#, true)
    g = PlaybackSchedNext(s2, 10100#, false, "miss")
    check("a start less than 1 s after the last waits the rest of the gap", g.action = "wait" and g.ms = 900#)
    check("and starts when the gap is over", PlaybackSchedNext(s2, 11000#, false, "miss").action = "start")
    check("the wait is the longer of the quiet period and the gap", PlaybackSchedNext(s2, 10100#, false, "miss").ms = 900#)
    s3 = PlaybackSchedNew()
    PlaybackSchedStarted(s3, "a", 10000#)
    PlaybackSchedEnded(s3)
    PlaybackSchedWant(s3, "b", 10950#, false)
    check("a late landing is held by its quiet period when that is longer", PlaybackSchedNext(s3, 10950#, false, "miss").ms = 150#)
    ' --- the cache
    s4 = PlaybackSchedNew()
    PlaybackSchedWant(s4, "a", 1000#, true)
    check("a pending item that is by now a hit is dropped, not asked", PlaybackSchedNext(s4, 1000#, false, "subtitles").action = "none" and s4.pending = invalid)
    PlaybackSchedWant(s4, "a", 1000#, true)
    check("so is a remembered failure and a none", PlaybackSchedNext(s4, 1000#, false, "failed").action = "none" and s4.pending = invalid)
    ' --- teardown keeps the gap
    s5 = PlaybackSchedNew()
    PlaybackSchedStarted(s5, "a", 20000#)
    PlaybackSchedWant(s5, "b", 20100#, true)
    PlaybackSchedDrop(s5)
    check("a drop clears the pending item", s5.pending = invalid and PlaybackSchedNext(s5, 20200#, false, "miss").action = "none")
    check("and keeps the last start time and the running node", s5.lastStartMs = 20000# and s5.running = "a")
    PlaybackSchedEnded(s5)
    PlaybackSchedWant(s5, "c", 20300#, true)
    check("the gap still holds after a drop", PlaybackSchedNext(s5, 20300#, false, "miss").action = "wait")
    ' --- the clock and bad input
    s6 = PlaybackSchedNew()
    PlaybackSchedStarted(s6, "a", 90000#)
    PlaybackSchedEnded(s6)
    PlaybackSchedWant(s6, "b", 50#, true)
    check("a clock that went backwards waits at most the whole gap", PlaybackSchedNext(s6, 50#, false, "miss").ms = 1000#)
    PlaybackSchedWant(s6, invalid, 50#, true)
    PlaybackSchedWant(s6, "", 50#, true)
    PlaybackSchedWant(s6, string(65, "x"), 50#, true)
    check("a want that is not an id is ignored", s6.pending = "b")
    check("a guide tune or the launch has no quiet period", s6.readyAtMs = 50#)
end sub
