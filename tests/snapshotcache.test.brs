' Headless tests of app/SnapshotCache.bs, app/SnapshotCacheKept.bs and platform/SnapshotCacheFile.bs: the library kept between launches (#259). Synthetic ids and titles only.
' The real file system is not here: `io` is a stand-in with the calls the store uses (a device check covers roFileSystem, ReadAsciiFile and WriteAsciiFile).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function fakeIo() as object
    return {
        files: {},
        failWrite: false,
        failRename: false,
        exists: function(path as string) as boolean
            return m.files.doesExist(path)
        end function,
        size: function(path as string) as integer
            if not m.files.doesExist(path)
                return -1
            end if
            return len(m.files[path])
        end function,
        ' Stands in for md5: the same text gives the same value, a different text a different one.
        digest: function(text as string) as string
            return "#" + text
        end function,
        read: function(path as string) as string
            if not m.files.doesExist(path)
                return ""
            end if
            return m.files[path]
        end function,
        write: function(path as string, text as string) as boolean
            if m.failWrite
                return false
            end if
            m.files[path] = text
            return true
        end function,
        remove: function(path as string) as boolean
            m.files.delete(path)
            return true
        end function,
        copy: function(fromPath as string, toPath as string) as boolean
            if not m.files.doesExist(fromPath) then return false
            m.files[toPath] = m.files[fromPath]
            return true
        end function,
        rename: function(fromPath as string, toPath as string) as boolean
            if m.failRename or m.files.doesExist(toPath) or not m.files.doesExist(fromPath)
                return false
            end if
            m.files[toPath] = m.files[fromPath]
            m.files.delete(fromPath)
            return true
        end function
    }
end function

function fakeSection() as object
    return {
        values: {},
        Exists: function(key as string) as boolean
            return m.values.doesExist(key)
        end function,
        Read: function(key as string) as string
            if not m.values.doesExist(key)
                return ""
            end if
            return m.values[key]
        end function,
        Write: function(key as string, value as string) as boolean
            m.values[key] = value
            return true
        end function,
        Delete: function(key as string) as boolean
            return m.values.delete(key)
        end function,
        Flush: function() as boolean
            return true
        end function
    }
end function

function fakeRegistry() as object
    return {
        space: 30000,
        GetSpaceAvailable: function() as integer
            return m.space
        end function
    }
end function

function hex(n as integer) as string
    s = n.toStr()
    return String(32 - len(s), "0") + s
end function

function rawLibrary() as object
    items = []
    items.push({ id: hex(1), name: "Synthetic Movie", kind: "movie", libraryId: hex(900), seriesId: invalid, seasonId: invalid, productionYear: 1999, officialRating: "PG", genres: ["Comedy", "Family"], tags: [], studios: ["Synthetic Studio"], runtimeMs: 5400000#, createdAtMs: 1700000000123#, premiere: "1999-05-01", season: invalid, episode: invalid })
    items.push({ id: hex(2), name: "Épisode ünï 日本語", kind: "episode", libraryId: hex(900), seriesId: hex(500), seasonId: hex(501), productionYear: invalid, officialRating: "", genres: [], tags: ["t"], studios: [], runtimeMs: 1500000#, createdAtMs: 1779999999999#, premiere: invalid, season: 2, episode: 7 })
    items.push({ id: hex(3), name: invalid, kind: "movie", libraryId: hex(900), seriesId: invalid, seasonId: invalid, productionYear: invalid, officialRating: " ", genres: [], tags: [], studios: [], runtimeMs: 1000#, createdAtMs: -86400000#, premiere: invalid, season: invalid, episode: invalid })
    series = [{ id: hex(500), name: "Synthetic Show", officialRating: "TV-PG", genres: ["Drama"], tags: [], studios: ["Synthetic Studio"], providerIds: ["imdb", "tt0000001"] }]
    collections = [{ id: hex(700), name: "Synthetic Box", movies: [hex(1)], episodes: [hex(2)], series: [hex(500)], seasons: [hex(501)] }]
    return { items: items, series: series, collections: collections }
end function

function chosen(ids as object) as object
    return { state: LibraryChoiceStateChosen(), ids: ids }
end function

function sameText(a as dynamic, b as dynamic) as boolean
    return FormatJson(a, 1) = FormatJson(b, 1)
end function

sub Main()
    m.total = 0
    m.failed = 0

    ' ---- the key
    key = SnapshotCacheKeyOf(hex(10), hex(11), chosen([hex(900)]))
    check("key: an explicit choice has a key", key <> invalid)
    check("key: another server is another key", SnapshotCacheKeyOf(hex(12), hex(11), chosen([hex(900)])) <> key)
    check("key: another user is another key", SnapshotCacheKeyOf(hex(10), hex(13), chosen([hex(900)])) <> key)
    check("key: another ticked set is another key", SnapshotCacheKeyOf(hex(10), hex(11), chosen([hex(900), hex(901)])) <> key)
    check("key: no stored choice has no key (the libraries read depend on the server's listing)", SnapshotCacheKeyOf(hex(10), hex(11), { state: LibraryChoiceStateAbsent(), ids: [] }) = invalid)
    check("key: an unreadable choice has no key", SnapshotCacheKeyOf(hex(10), hex(11), { state: LibraryChoiceStateUnreadable(), ids: [] }) = invalid)
    check("key: an empty chosen list has no key", SnapshotCacheKeyOf(hex(10), hex(11), chosen([])) = invalid)
    check("key: bad inputs have no key", SnapshotCacheKeyOf(invalid, hex(11), chosen([hex(900)])) = invalid and SnapshotCacheKeyOf(hex(10), "", chosen([hex(900)])) = invalid and SnapshotCacheKeyOf(hex(10), hex(11), invalid) = invalid and SnapshotCacheKeyOf(hex(10), hex(11), chosen([7])) = invalid)

    ' ---- times
    for each ms in [0#, 1#, 999999#, 1000000#, 1700000000123#, 1779999999999#, 1999999999999999#, -1#, -86400000#, -1000000#, -1000001#]
        pair = SnapshotCacheSplit(ms)
        check("split: " + Str(ms) + " is two parts", pair <> invalid)
        if pair <> invalid
            check("split: " + Str(ms) + " joins back exactly", SnapshotCacheJoin(pair) = ms and pair[1] >= 0 and pair[1] < 1000000)
        end if
    end for
    check("split: a fraction is refused", SnapshotCacheSplit(1.5#) = invalid)
    check("split: past 2e15 is refused", SnapshotCacheSplit(2000000000000001#) = invalid and SnapshotCacheSplit(-2000000000000001#) = invalid)
    check("split: text is refused", SnapshotCacheSplit("1") = invalid and SnapshotCacheSplit(invalid) = invalid)
    check("join: wrong shapes are refused", SnapshotCacheJoin([1]) = invalid and SnapshotCacheJoin([1, 2, 3]) = invalid and SnapshotCacheJoin(["1", 2]) = invalid and SnapshotCacheJoin([1, 1000000]) = invalid and SnapshotCacheJoin([1, -1]) = invalid and SnapshotCacheJoin(5) = invalid)

    ' ---- the round trip
    raw = rawLibrary()
    text = SnapshotCacheEncode(key, 1780000000000#, raw)
    check("encode: text for a library", text <> invalid)
    back = SnapshotCacheDecode(text, key)
    check("decode: the same key reads it back", back.ok = true)
    check("decode: the saved time comes back exactly", back.ok = true and back.savedAtMs = 1780000000000#)
    check("decode: the raw lists come back unchanged (non-ASCII, empty and blank ratings, negative times, absent fields)", back.ok = true and sameText(back.items, raw.items) and sameText(back.series, raw.series) and sameText(back.collections, raw.collections))
    check("decode: times are exact Doubles", back.ok = true and back.items[1].createdAtMs = 1779999999999# and back.items[2].createdAtMs = -86400000# and back.items[0].runtimeMs = 5400000#)
    check("decode: an absent field is invalid, not a default", back.ok = true and back.items[2].name = invalid and back.items[0].seriesId = invalid and back.items[1].productionYear = invalid)
    check("decode: blank and empty ratings stay values of their own", back.ok = true and back.items[1].officialRating = "" and back.items[2].officialRating = " ")
    if back.ok
        before = PoolSnapshotOf(raw.items, raw.series, raw.collections)
        after = PoolSnapshotOf(back.items, back.series, back.collections)
        check("rebuild: the pool builds from both", before.ok = true and after.ok = true)
        check("rebuild: the same snapshot comes out of the kept lists", before.ok = true and after.ok = true and sameText(before.value, after.value))
        built = JfSnapBuild(back.items, back.series, back.collections)
        check("rebuild: JfSnapBuild adds the scheduler's details for items that have any", built.ok = true and built.value.details[hex(2)].season = 2 and built.value.details[hex(2)].episode = 7 and built.value.details[hex(1)].premiere = "1999-05-01" and not built.value.details.doesExist(hex(3)))
    end if

    ' ---- a text that is not exactly ours is a miss
    check("decode: another key is a miss", SnapshotCacheDecode(text, key + "x").ok = false)
    check("decode: text that is not JSON is a miss", SnapshotCacheDecode("not json", key).ok = false and SnapshotCacheDecode("", key).ok = false and SnapshotCacheDecode(invalid, key).ok = false)
    check("decode: a cut-short text is a miss", SnapshotCacheDecode(left(text, len(text) - 20), key).ok = false and SnapshotCacheDecode(left(text, 10), key).ok = false)
    check("decode: another format version is a miss", SnapshotCacheDecode(text.replace("""v"":1", """v"":2"), key).ok = false)
    check("decode: a key with another key is a miss", SnapshotCacheDecode("[]", key).ok = false and SnapshotCacheDecode("5", key).ok = false)
    bad = rawLibrary()
    bad.items[0].genres = [5]
    check("encode: a part that cannot be kept (a genre that is not text) still encodes, and decode refuses it", SnapshotCacheDecode(SnapshotCacheEncode(key, 1#, bad), key).ok = false)
    bad = rawLibrary()
    bad.items[0].runtimeMs = 1.5#
    check("encode: a time that is not whole ms keeps nothing", SnapshotCacheEncode(key, 1#, bad) = invalid)
    check("encode: no key keeps nothing", SnapshotCacheEncode(invalid, 1#, raw) = invalid)
    check("encode: a bad saved time keeps nothing", SnapshotCacheEncode(key, "x", raw) = invalid)
    check("encode: lists that are not lists keep nothing", SnapshotCacheEncode(key, 1#, { items: 1, series: [], collections: [] }) = invalid)
    unknown = text.replace("""i"":""", """zz"":""")
    check("decode: a record with a key we do not write is a miss", SnapshotCacheDecode(unknown, key).ok = false)
    check("unpack: a key named like a table method is refused too", SnapshotCacheItemUnpack({ i: "a", k: "movie", l: "b", count: "x" }) = invalid)
    for each bad in [{ n: 5 }, { p: invalid }, { y: 1.5 }, { se: "1" }, { g: "Drama" }, { rt: [1] }, { ca: "2" }]
        record = { i: "a", k: "movie", l: "b" }
        record.append(bad)
        check("unpack: a field of the wrong shape is refused (" + bad.keys()[0] + ")", SnapshotCacheItemUnpack(record) = invalid)
    end for
    noId = rawLibrary()
    noId.items[0].id = invalid
    check("decode: an item with no id is a miss", SnapshotCacheDecode(SnapshotCacheEncode(key, 1#, noId), key).ok = false)

    ' ---- a walk and a refresh list the same library in different orders (#259)
    other = rawLibrary()
    for each list in [other.items, other.series, other.collections]
        list.reverse()
    end for
    check("encode: the order the lists came in does not change the text", SnapshotCacheEncode(key, 1#, other) = SnapshotCacheEncode(key, 1#, rawLibrary()) and other.items[0].id = rawLibrary().items.peek().id)

    ' ---- the file
    io = fakeIo()
    check("file: nothing there is a miss", SnapshotCacheFileRead(io, key).why = "Absent")
    io.files[SnapshotCacheNewPath()] = "half"
    check("file: only a staged write is a miss that says so", SnapshotCacheFileRead(io, key).why = "Staged")
    io.files.delete(SnapshotCacheNewPath())
    check("file: write keeps it", SnapshotCacheFileWrite(io, key, 1780000000000#, raw) = true)
    first = SnapshotCacheFileRead(io, key).digest
    check("digest: the read's is the write's", first = raw.digest and first <> "")
    SnapshotCacheFileWrite(io, key, 1780000999000#, raw)
    check("digest: the same library saved later has the same one", SnapshotCacheFileRead(io, key).digest = first)
    changed = rawLibrary()
    changed.items.pop()
    SnapshotCacheFileWrite(io, key, 1780000000000#, changed)
    check("digest: a changed library has another", SnapshotCacheFileRead(io, key).digest <> first)
    SnapshotCacheFileWrite(io, key, 1780000000000#, raw)

    ' ---- The libraries held though unlisted
    gone = rawLibrary()
    gone.missing = {}
    gone.missing[hex(2)] = 1780000000000#
    text = SnapshotCacheEncode(key, 1780000000000#, gone)
    check("missing: read back", SnapshotCacheDecode(text, key).missing[hex(2)] = 1780000000000#)
    check("missing: a time that is not one is a miss", SnapshotCacheDecode(text.Replace(Chr(34) + "missing" + Chr(34) + ":{", Chr(34) + "missing" + Chr(34) + ":{" + Chr(34) + "x" + Chr(34) + ":1,"), key).ok = false)

    ' ---- A walk that read what is already kept writes nothing, for a day
    held = SnapshotCacheFileRead(io, key)
    io.failWrite = true
    check("unchanged: the same library is not written again", SnapshotCacheFileWrite(io, key, 1780000999000#, raw, held) and SnapshotCacheFileRead(io, key).savedAtMs = 1780000000000#)
    check("unchanged: a changed library is", not SnapshotCacheFileWrite(io, key, 1780000999000#, changed, held))
    io.failWrite = false
    check("unchanged: a day later it is, for its saved time", SnapshotCacheFileWrite(io, key, 1780086400000#, raw, held) and SnapshotCacheFileRead(io, key).savedAtMs = 1780086400000#)
    check("unchanged: a clock that went back writes", SnapshotCacheFileWrite(io, key, 1779999999000#, raw, SnapshotCacheFileRead(io, key)) and SnapshotCacheFileRead(io, key).savedAtMs = 1779999999000#)
    held = SnapshotCacheFileRead(io, key)
    io.files.delete(SnapshotCachePath())
    check("unchanged: a file evicted since the read is written again", SnapshotCacheFileWrite(io, key, 1779999999000#, raw, held) and io.files.doesExist(SnapshotCachePath()))
    SnapshotCacheFileWrite(io, key, 1780000000000#, raw)

    ' ---- The kept choice (app/LineupKept.bs) ----
    section = fakeSection()
    registry = fakeRegistry()
    print1 = LineupKeptFingerprint(io, "abc", "1.0.0", "s", "u", -300, "", true)
    plan = { on: [[3, 3], [17, 650]], shelf: { tooThin: [5, 9], optIn: [504] } }
    day = 20812#
    check("plan: no content, no fingerprint", LineupKeptFingerprint(io, invalid, "1.0.0", "s", "u", -300, "", true) = invalid and LineupKeptFingerprint(io, "", "1.0.0", "s", "u", -300, "", true) = invalid)
    echo = { digest: function(text as string) as string
            return text
        end function }
    check("plan: the catalog's version is in the fingerprint", instr(1, LineupKeptFingerprint(echo, "abc", "1.0.0", "s", "u", -300, "", true), "|1.0.0|" + StarterCatalogVersion().toStr() + "|") > 0)
    old = fakeSection()
    old.Write(LineupKeptSlot(), "thin 1" + Chr(10) + print1)
    check("plan: an earlier version's value is a miss", LineupKeptRead(old, print1, "ctx", "base", false, day) = invalid)
    old.Write(LineupKeptSlot(), ["plan 4", print1, "ctx", "base", "none", day.toStr(), "3:3,17", "", ""].join(Chr(10)))
    check("plan: a corrupt channels line is a miss", LineupKeptRead(old, print1, "ctx", "base", false, day) = invalid)
    check("plan: nothing kept is a miss", LineupKeptRead(section, print1, "ctx", "base", false, day) = invalid)
    check("plan: kept", LineupKeptWrite(section, registry, print1, "ctx", "base", false, day, plan))
    kept = LineupKeptRead(section, print1, "ctx", "base", false, day)
    check("plan: channels read back", kept <> invalid and FormatJson(kept.on) = FormatJson(plan.on))
    check("plan: shelf read back", kept <> invalid and FormatJson(kept.shelf.tooThin) = "[5,9]" and FormatJson(kept.shelf.optIn) = "[504]")
    check("plan: a choice made afresh has its channels as the basis", kept <> invalid and FormatJson(kept.basis) = "[3,17]")
    other = fakeSection()
    LineupKeptWrite(other, registry, print1, "ctx", "base", false, day, { on: [[3, 3]], shelf: {}, basis: [3, 17] })
    check("plan: the basis read back", FormatJson(LineupKeptRead(other, print1, "ctx", "base", false, day).basis) = "[3,17]")
    check("plan: another day misses", LineupKeptRead(section, print1, "ctx", "base", false, day + 1#) = invalid)
    ' Today's channels hold through a library change (the context), and through nothing else.
    context = LineupKeptFingerprint(io, "context", "1.0.0", "s", "u", -300, "", true)
    today = fakeSection()
    check("plan: kept with its context", LineupKeptWrite(today, registry, print1, context, "base", false, day, plan) and not LineupKeptRead(today, print1, context, "base", false, day).held)
    grown = LineupKeptRead(today, LineupKeptFingerprint(io, "abd", "1.0.0", "s", "u", -300, "", true), context, "base", false, day)
    check("plan: a changed library keeps today's channels", grown <> invalid and grown.held and FormatJson(grown.on) = FormatJson(plan.on))
    ' The build after a change keeps the held choice under the new library's fingerprint, and the next change holds it again.
    after = LineupKeptFingerprint(io, "abd", "1.0.0", "s", "u", -300, "", true)
    check("plan: the held choice is kept again", LineupKeptWrite(today, registry, after, context, "base", false, day, grown) and not LineupKeptRead(today, after, context, "base", false, day).held)
    again = LineupKeptRead(today, LineupKeptFingerprint(io, "abe", "1.0.0", "s", "u", -300, "", true), context, "base", false, day)
    check("plan: and holds through the next change", again <> invalid and again.held and FormatJson(again.on) = FormatJson(plan.on))
    check("plan: the next day plans afresh", LineupKeptRead(today, "new", context, "base", false, day + 1#) = invalid)
    for each other in [["1.0.1", "u", -300, "", true], ["1.0.0", "v", -300, "", true], ["1.0.0", "u", 0, "", true], ["1.0.0", "u", -300, "", false]]
        check("plan: any other input misses", LineupKeptRead(today, "new", LineupKeptFingerprint(io, "context", other[0], "s", other[1], other[2], other[3], other[4]), "other base", false, day) = invalid)
    end for
    ' The viewer changing a channel holds the rest, and marks the choice edited; a reset does not.
    edited = LineupKeptRead(today, "new", "other context", "base", true, day)
    check("plan: a channel change holds the rest", edited <> invalid and edited.held and edited.edited and FormatJson(edited.on) = FormatJson(plan.on))
    check("plan: a library change is not an edit", not grown.edited)
    chosen = fakeSection()
    LineupKeptWrite(chosen, registry, print1, context, "base", true, day, plan)
    check("plan: a reset plans afresh", LineupKeptRead(chosen, "new", "other context", "base", false, day) = invalid)
    empty = fakeSection()
    LineupKeptWrite(empty, registry, print1, context, "base", false, day, { on: [], shelf: { empty: [3] } })
    held = fakeSection()
    LineupKeptWrite(held, registry, print1, context, "base on", false, day, plan)
    check("household: a change waits while today's choice is under the other flag", LineupKeptHousehold(held, "base on", day, false) = true)
    check("household: the flag the day was built under stays", LineupKeptHousehold(held, "base off", day, true) = true)
    check("household: the next day takes the new flag", LineupKeptHousehold(held, "base on", day + 1#, false) = false)
    check("household: nothing kept applies at once", LineupKeptHousehold(fakeSection(), "base on", day, false) = false and LineupKeptHousehold(held, invalid, day, false) = false)
    check("plan: with no channel there is nothing to hold", LineupKeptRead(empty, "new", context, "base", false, day) = invalid)
    check("plan: no fingerprint keeps and reads nothing", not LineupKeptWrite(section, registry, invalid, "ctx", "base", false, day, plan) and LineupKeptRead(section, invalid, "ctx", "base", false, day) = invalid)
    check("plan: an answer that says nothing is not kept", not LineupKeptWrite(section, registry, print1, "ctx", "base", false, day, { on: [], shelf: {} }))
    none = fakeSection()
    check("plan: nothing on but reasons is kept", LineupKeptWrite(none, registry, print1, "ctx", "base", false, day, { on: [], shelf: { empty: [3] } }) and LineupKeptRead(none, print1, "ctx", "base", false, day).on.count() = 0)
    registry.space = 100
    check("plan: a full registry keeps the old answer", not LineupKeptWrite(section, registry, print1, "ctx", "base", false, day, { on: [[3, 3], [17, 17], [20, 20]], shelf: {} }) and LineupKeptRead(section, print1, "ctx", "base", false, day).on.count() = 2)

    ' ---- The kept pools ----
    files = fakeIo()
    check("pools: nothing kept is a miss", LineupKeptPoolsRead(files, print1) = invalid)
    check("pools: kept and read back", LineupKeptPoolsWrite(files, print1, { "3": [0, 2] }) and LineupKeptPoolsRead(files, print1).lookup("3").count() = 2)
    check("pools: another fingerprint misses", LineupKeptPoolsRead(files, print1 + "x") = invalid and LineupKeptPoolsRead(files, invalid) = invalid and not LineupKeptPoolsWrite(files, invalid, {}))
    files.files[LineupKeptPoolsPath()] = left(files.files[LineupKeptPoolsPath()], 20)
    check("pools: a cut-short file is a miss", LineupKeptPoolsRead(files, print1) = invalid)
    check("pools: why it missed", KeptWhyMissed(files, LineupKeptPoolsPath()) = "unparsed")
    files.files[LineupKeptPoolsPath()] = ""
    check("pools: an empty file says so", KeptWhyMissed(files, LineupKeptPoolsPath()) = "empty")
    files.files.delete(LineupKeptPoolsPath())
    files.files.delete(KeptSparePath(LineupKeptPoolsPath()))
    check("pools: no file says so", KeptWhyMissed(files, LineupKeptPoolsPath()) = "absent")
    whole = files.write
    ' A full cachefs: takes part of the text and says it went well (#278).
    files.write = function(path as string, text as string) as boolean
        m.files[path] = left(text, 10)
        return true
    end function
    check("pools: a short write is not kept", not LineupKeptPoolsWrite(files, print1, { "3": [0, 2] }) and files.files.count() = 0)
    files.write = whole
    ' A write that is not kept leaves the spare as it was, and a failed rename leaves none (#278).
    LineupKeptPoolsWrite(files, print1, { "3": [7] })
    spare = KeptSparePath(LineupKeptPoolsPath())
    older = files.files[spare]
    files.write = function(path as string, text as string) as boolean
        m.files[path] = left(text, 10)
        return true
    end function
    check("pools: a short write leaves the spare", not LineupKeptPoolsWrite(files, print1, { "3": [8] }) and files.files[spare] = older)
    files.write = whole
    files.failRename = true
    check("pools: a failed rename is served by the spare", LineupKeptPoolsWrite(files, print1, { "3": [9] }) and LineupKeptPoolsRead(files, print1).lookup("3")[0] = 9)
    files.failRename = false
    ' A spare that cannot be written, then a failed rename: nothing is left to serve, and the answer says so.
    files.files.clear()
    files.write = function(path as string, text as string) as boolean
        if left(path, 5) = "tmp:/" then return false
        m.files[path] = text
        return true
    end function
    files.failRename = true
    check("pools: a failed spare and rename keep nothing", not LineupKeptPoolsWrite(files, print1, { "3": [9] }) and LineupKeptPoolsRead(files, print1) = invalid and files.files.count() = 0)
    files.failRename = false
    files.write = whole
    files.files.clear()
    check("pools: kept over an older file", LineupKeptPoolsWrite(files, print1, { "3": [0] }) and LineupKeptPoolsWrite(files, print1, { "3": [1, 2] }) and LineupKeptPoolsRead(files, print1).lookup("3").count() = 2)
    ' The system takes the new file before anything else spares it: what is put back is the new one, not the file spared at launch (#278).
    KeptFilesSpare(files)
    LineupKeptPoolsWrite(files, print1, { "3": [2] })
    files.files.delete(LineupKeptPoolsPath())
    KeptFilesRestore(files)
    check("pools: an older spare is not put back over a newer write", LineupKeptPoolsRead(files, print1).lookup("3")[0] = 2)
    check("pools: nothing is left staged", not files.files.doesExist(KeptStagedPath(LineupKeptPoolsPath())))
    ' The system takes the file between the launch and the read: the spare serves (#278).
    files.files[KeptSparePath(LineupKeptPoolsPath())] = files.files[LineupKeptPoolsPath()]
    files.files.delete(LineupKeptPoolsPath())
    check("pools: read from the spare when the file is gone", LineupKeptPoolsRead(files, print1).lookup("3")[0] = 2)
    SnapshotCacheFileClear(files)
    check("pools: sign-out clears the file", files.files.count() = 0)
    check("file: only the real name is left", cachedCount(io) = 1 and io.files.doesExist(SnapshotCachePath()))
    read = SnapshotCacheFileRead(io, key)
    check("file: read gives the lists back", read.ok = true and sameText(read.items, raw.items))
    check("file: a read for another account or choice is a miss and drops the file (the next walk writes its own)", SnapshotCacheFileRead(io, key + "x").ok = false and io.files.count() = 0)
    SnapshotCacheFileWrite(io, key, 1780000000000#, raw)
    check("file: write again replaces it", SnapshotCacheFileWrite(io, key, 1780000001000#, raw) = true and cachedCount(io) = 1 and SnapshotCacheFileRead(io, key).savedAtMs = 1780000001000#)
    io.files[SnapshotCachePath()] = "{ corrupt"
    check("file: a corrupt file is a miss and is deleted", SnapshotCacheFileRead(io, key).why = "Unreadable" and not io.files.doesExist(SnapshotCachePath()))
    io.files[SnapshotCachePath()] = String(SnapshotCacheMaxChars() * 4 + 1, "a")
    check("file: an oversized file is a miss and is deleted unread", SnapshotCacheFileRead(io, key).why = "Size" and not io.files.doesExist(SnapshotCachePath()))
    check("file: a nil key reads nothing", SnapshotCacheFileRead(io, invalid).ok = false)

    io = fakeIo()
    io.failWrite = true
    check("file: a failed write keeps nothing and leaves nothing", SnapshotCacheFileWrite(io, key, 1#, raw) = false and io.files.count() = 0)
    io = fakeIo()
    io.failRename = true
    check("file: a failed rename leaves no half file, only the spare", SnapshotCacheFileWrite(io, key, 1#, raw) = true and cachedCount(io) = 0 and io.files.count() = 1 and io.files.doesExist(KeptSparePath(SnapshotCachePath())))
    io = fakeIo()
    io.files[SnapshotCacheNewPath()] = "left over"
    check("file: a left-over staged file does not get in the way", SnapshotCacheFileWrite(io, key, 1#, raw) = true and cachedCount(io) = 1)
    check("file: no key keeps nothing", SnapshotCacheFileWrite(io, invalid, 1#, raw) = false)

    check("there: the library alone", KeptFilesThere(io) = 1)
    io.files[SnapshotCacheNewPath()] = "x"
    io.files[LineupKeptPoolsPath()] = "x"
    io.files[KeptDaysPath()] = "x"
    check("there: one bit a file", KeptFilesThere(io) = 15)
    SnapshotCacheFileClear(io)
    check("there: none", KeptFilesThere(io) = 0)
    check("clear: both files go", io.files.count() = 0)
    io.files[SnapshotCacheNewPath()] = "x"
    io.files[SnapshotCachePath()] = "y"
    SnapshotCacheFileClear(io)
    check("clear: a staged file goes too", io.files.count() = 0)

    ' ---- the system takes kept files while the channel runs (#259, stick trace): the library and the pools go, the days stay
    io = fakeIo()
    check("spare: kept", SnapshotCacheFileWrite(io, key, 1#, raw) = true)
    io.write(LineupKeptPoolsPath(), "pools")
    io.write(KeptDaysPath(), "days")
    KeptFilesSpare(io)
    io.remove(SnapshotCachePath())
    io.remove(LineupKeptPoolsPath())
    check("spare: the library and the pools are put back", KeptFilesRestore(io) = 5 and KeptFilesThere(io) = 13)
    check("spare: the next launch reads the library", SnapshotCacheFileRead(io, key).ok)
    check("spare: nothing to put back", KeptFilesRestore(io) = 0)
    io.write(SnapshotCachePath(), "cut short")
    check("spare: a file that does not decode", not SnapshotCacheFileRead(io, key).ok)
    check("spare: and its spare is not put back", KeptFilesRestore(io) = 0 and not io.exists(SnapshotCachePath()))
    check("spare: kept again", SnapshotCacheFileWrite(io, key, 2#, raw) = true)
    KeptFilesSpare(io)
    SnapshotCacheFileClear(io)
    check("spare: a sign-out leaves no copy to put back", KeptFilesRestore(io) = 0 and io.files.count() = 0)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

' How many files a fake io holds in cachefs:/ (the tmp:/ spares aside).
function cachedCount(io as object) as integer
    count = 0
    for each path in io.files
        if left(path, 8) = "cachefs:" then count++
    end for
    return count
end function
