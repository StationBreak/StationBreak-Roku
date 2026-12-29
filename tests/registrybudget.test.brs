' Headless tests of the registry budget (#135): the session write and the per-account channel-choice writes share ONE small registry, and a full
' registry must never clear the stored session. A stand-in registry with a byte limit shared by its sections; synthetic ids and a made-up host only.
' Covers source/platform/RegistryBudget.bs, SessionStoreWrite (source/platform/SessionStore.bs) and the choice store (source/app/ViewerChoices.bs).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' A stand-in for the channel's registry: sections that count key and value characters against one limit. A Write that would pass the limit
' returns false and changes nothing; `failAfter` (when >= 0) makes the write after that many more writes fail once (a transient fault).
function fakeRegistry(limit as integer) as object
    reg = { limit: limit, sections: {}, failAfter: -1, unknownSpace: false, stuck: false, stickAfterFail: false, flushLog: [], writeLog: [], badSpaceType: false, flushFails: false }
    reg.used = function() as integer
        total = 0
        for each name in m.sections
            for each key in m.sections[name].values
                total = total + len(key) + len(m.sections[name].values[key])
            end for
        end for
        return total
    end function
    reg.GetSpaceAvailable = function() as dynamic
        if m.unknownSpace
            return -1
        end if
        if m.badSpaceType
            return "plenty"
        end if
        return m.limit - m.used()
    end function
    reg.section = function(name as string) as object
        if not m.sections.doesExist(name)
            s = { values: {}, registry: m }
            s.Read = function(key as string) as string
                if m.values.doesExist(key)
                    return m.values[key]
                end if
                return ""
            end function
            s.Write = function(key as string, value as string) as boolean
                r = m.registry
                if r.stuck
                    return false
                end if
                if r.failAfter = 0
                    r.failAfter = -1
                    r.stuck = r.stickAfterFail
                    return false
                end if
                if r.failAfter > 0
                    r.failAfter = r.failAfter - 1
                end if
                old = 0
                if m.values.doesExist(key)
                    old = len(key) + len(m.values[key])
                end if
                if r.used() - old + len(key) + len(value) > r.limit
                    return false
                end if
                m.values[key] = value
                m.registry.writeLog.push({ token: m.Read("token"), host: m.Read("host") })
                return true
            end function
            s.Delete = function(key as string) as boolean
                m.values.delete(key)
                m.registry.writeLog.push({ token: m.Read("token"), host: m.Read("host") })
                return true
            end function
            s.Exists = function(key as string) as boolean
                return m.values.doesExist(key)
            end function
            s.Flush = function() as boolean
                if m.registry.flushFails
                    return false
                end if
                m.registry.flushLog.push({ token: m.Read("token"), userId: m.Read("userId") })
                return true
            end function
            s.GetKeyList = function() as object
                keys = []
                for each key in m.values
                    keys.push(key)
                end for
                return keys
            end function
            m.sections[name] = s
        end if
        return m.sections[name]
    end function
    return reg
end function

function serverId() as string
    return "11111111222222223333333344444444"
end function

function userId(n as integer) as string
    return "0000000000000000000000000000000" + n.toStr()
end function

function address() as object
    return JfServerAddress("https", "media.example.com", 8920, "/jf", false).value
end function

function session(n as integer, token as string) as object
    return { address: address(), acknowledgement: invalid, userId: userId(n), token: token, deviceId: "0123456789abcdef0123456789abcdef", serverId: serverId() }
end function

function sessionAt(n as integer, token as string, host as string) as object
    s = session(n, token)
    s.address = JfServerAddress("https", host, 8920, "/jf", false).value
    return s
end function

function choicesKey(n as integer) as string
    return ViewerChoicesKey(serverId(), userId(n))
end function

function choicesText(size as integer) as string
    return "choices 1" + chr(10) + string(size, "a")
end function

' The session store's section and the choices' section of one registry, and a budget over them for the account `n` (the one never evicted).
function budgetFor(reg as object, n as integer, reserve as integer) as object
    return RegistryBudgetNew(reg, reg.section("stationbreak.lineup"), choicesKey(n), ViewerChoicesEvictOldest, ViewerChoicesEvictable, reserve)
end function

function sessionBytes(token as string) as integer
    reg = fakeRegistry(100000)
    SessionStoreWrite(reg.section("stationbreak.session"), session(1, token), invalid)
    return reg.used()
end function

sub main()
    m.total = 0
    m.failed = 0
    testSessionWrite()
    testRestore()
    testChoicesWrite()
    testAccountCap()
    testForget()
    testReserve()
    testFailClosed()
    testNoWastedEviction()
    testOddRegistries()
    testLibraryChoice()
    testFirstVisit()
    testFirstSync()
    testPausedPlaceStore()
    testHouseholdFlag()
    print "DONE " + str(m.total).trim() + " checks, " + str(m.failed).trim() + " failed"
end sub

sub testSessionWrite()
    need = sessionBytes("tok-secret-0001")
    check("the session has a size", need > 100)
    ' Room enough: written, nothing evicted.
    reg = fakeRegistry(need + 600)
    reg.section("stationbreak.lineup").Write(choicesKey(2), choicesText(100))
    store = reg.section("stationbreak.session")
    check("a session write with room succeeds", SessionStoreWrite(store, session(1, "tok-secret-0001"), budgetFor(reg, 1, 0)))
    check("and nothing was evicted", reg.section("stationbreak.lineup").Exists(choicesKey(2)))
    ' A registry the choices have filled: the OLDEST other account is evicted, the current account's choices stay, the session is kept.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(100))
    lineup.Write(choicesKey(3), choicesText(100))
    lineup.Write(choicesKey(1), choicesText(80))
    lineup.Write("order", choicesKey(2) + " " + choicesKey(3) + " " + choicesKey(1))
    reg.limit = reg.used() + need - 40
    store = reg.section("stationbreak.session")
    check("the registry is too full for the session", reg.GetSpaceAvailable() < need)
    ok = SessionStoreWrite(store, session(1, "tok-secret-0001"), budgetFor(reg, 1, 0))
    check("a full registry still keeps the session", ok)
    check("the session reads back", SessionStoreRead(store, "0123456789abcdef0123456789abcdef") <> invalid)
    check("the oldest other account was evicted first", not lineup.Exists(choicesKey(2)))
    check("the current account's choices were never evicted", lineup.Exists(choicesKey(1)))
    check("only as many as needed were evicted", lineup.Exists(choicesKey(3)))
    ' Legacy values (in no order list) are older than any listed one.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(100))
    lineup.Write(choicesKey(3), choicesText(100))
    lineup.Write(choicesKey(1), choicesText(80))
    lineup.Write("order", choicesKey(3) + " " + choicesKey(1))
    reg.limit = reg.used() + need - 40
    SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 0))
    check("a value in no order list is evicted before a listed one", not lineup.Exists(choicesKey(2)) and lineup.Exists(choicesKey(3)))
    ' Nothing evictable and still no room: false, and the PREVIOUS valid session is untouched.
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    check("an old session is written", SessionStoreWrite(store, session(1, "tok-secret-0001"), invalid))
    reg.section("stationbreak.lineup").Write(choicesKey(1), choicesText(20))
    reg.limit = reg.used() + 40
    longer = "tok-secret-0001" + string(200, "z")
    check("a session that cannot fit is refused", not SessionStoreWrite(store, session(1, longer), budgetFor(reg, 1, 0)))
    kept = SessionStoreRead(store, "0123456789abcdef0123456789abcdef")
    check("the previous session was not cleared", kept <> invalid and kept.token = "tok-secret-0001")
    check("the current account's choices were not evicted", reg.section("stationbreak.lineup").Exists(choicesKey(1)))
    ' Space unknown (a platform that does not say): the write is tried as it was.
    reg = fakeRegistry(100000)
    reg.unknownSpace = true
    check("unknown space does not block a session write", SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 0)))
end sub

sub testRestore()
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    check("a first session is written", SessionStoreWrite(store, session(1, "tok-secret-0001"), invalid))
    reg.failAfter = 3
    check("a write that fails midway returns false", not SessionStoreWrite(store, session(2, "tok-secret-0002"), invalid))
    reg.failAfter = -1
    kept = SessionStoreRead(store, "0123456789abcdef0123456789abcdef")
    check("the previous valid session is restored, not cleared", kept <> invalid and kept.token = "tok-secret-0001" and kept.userId = userId(1))
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    reg.failAfter = 3
    check("a failed first write returns false", not SessionStoreWrite(store, session(1, "tok-secret-0001"), invalid))
    reg.failAfter = -1
    check("and leaves no part of a session", SessionStoreRead(store, "0123456789abcdef0123456789abcdef") = invalid and store.values.count() = 0)
    ' The flush failing, with an old session: restored too.
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    SessionStoreWrite(store, session(1, "tok-secret-0001"), invalid)
    store.Flush = function() as boolean
        m.registry.flushLog.push({ token: m.Read("token"), userId: m.Read("userId") })
        return false
    end function
    check("a failed flush returns false", not SessionStoreWrite(store, session(2, "tok-secret-0002"), invalid))
    check("and it fails closed: no token is left", store.Read("token") = "")
    persistedOk = true
    for each entry in reg.flushLog
        if entry.token <> "" and not ((entry.token = "tok-secret-0001" and entry.userId = userId(1)) or (entry.token = "tok-secret-0002" and entry.userId = userId(2)))
            persistedOk = false
        end if
    end for
    check("and nothing it persisted was ever a mixed session", persistedOk and reg.flushLog.count() > 1)
end sub

sub testChoicesWrite()
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    budget = budgetFor(reg, 1, 0)
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    check("a choices write with a budget succeeds", ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budget))
    check("and the account is last in the order list", lineup.Read("order") = choicesKey(1))
    check("a second account goes after it", ViewerChoicesWrite(lineup, serverId(), userId(2), choices, budgetFor(reg, 2, 0)) and lineup.Read("order") = choicesKey(1) + " " + choicesKey(2))
    check("writing the first again moves it to the end", ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budget) and lineup.Read("order") = choicesKey(2) + " " + choicesKey(1))
    check("the old four-argument shape still reads back", ViewerChoicesRead(lineup, serverId(), userId(1)).count() = 1)
end sub

sub testAccountCap()
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    check("the cap is three accounts", ViewerChoicesMaxAccounts() = 3)
    for n = 1 to 4
        ViewerChoicesWrite(lineup, serverId(), userId(n), choices, budgetFor(reg, n, 0))
    end for
    check("a fourth account evicts the oldest", not lineup.Exists(choicesKey(1)) and lineup.Exists(choicesKey(2)) and lineup.Exists(choicesKey(4)))
    check("the order list names the three kept", lineup.Read("order") = choicesKey(2) + " " + choicesKey(3) + " " + choicesKey(4))
end sub

sub testForget()
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budgetFor(reg, 1, 0))
    ViewerChoicesWrite(lineup, serverId(), userId(2), choices, budgetFor(reg, 2, 0))
    check("forget removes the value and its place in the order", ViewerChoicesForget(lineup, serverId(), userId(1)) and not lineup.Exists(choicesKey(1)) and lineup.Read("order") = choicesKey(2))
    ViewerChoicesForget(lineup, serverId(), userId(2))
    check("forgetting the last account leaves no order value", not lineup.Exists("order"))
    ' An order value with junk in it reads as no order (and never as part of one).
    lineup.Write("order", "choices.x.y junk " + choicesKey(2))
    lineup.Write(choicesKey(2), choicesText(10))
    check("junk in the order list is ignored", ViewerChoicesOrder(lineup).count() = 1)
end sub

sub testReserve()
    ' A choices write that would leave less than the reserve evicts older accounts first, never its own.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(250))
    lineup.Write(choicesKey(3), choicesText(250))
    lineup.Write("order", choicesKey(2) + " " + choicesKey(3))
    reg.limit = reg.used() + 400
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    check("a write that keeps the reserve evicts the oldest other account", ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budgetFor(reg, 1, 400)))
    check("the oldest was evicted, the newer kept", not lineup.Exists(choicesKey(2)) and lineup.Exists(choicesKey(3)))
    check("the reserve is still free", reg.GetSpaceAvailable() >= 400)
    ' Nothing to evict and the reserve cannot be kept: the write is refused and nothing changes.
    reg = fakeRegistry(500)
    lineup = reg.section("stationbreak.lineup")
    before = reg.used()
    check("a write that cannot keep the reserve is refused", not ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budgetFor(reg, 1, 480)))
    check("and nothing changed", reg.used() = before)
    ' Unknown space: the write goes ahead.
    reg = fakeRegistry(500)
    reg.unknownSpace = true
    check("unknown space does not block a choices write", ViewerChoicesWrite(reg.section("stationbreak.lineup"), serverId(), userId(1), choices, budgetFor(reg, 1, 480)))
    check("the real reserve covers the largest session (derived from the JfMax constants)", RegistryBudgetReserve() >= JfMaxSecretChars() + JfMaxAddressInputChars() + JfMaxHostChars() + 64 + 200 + 32)
end sub

' A session write that fails never leaves a mixed session on disk (the token of one server beside the address of another), and never flushes a half-written one.
sub testFailClosed()
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    SessionStoreWrite(store, session(1, "tok-secret-0001"), invalid)
    reg.flushLog = []
    reg.failAfter = 3
    check("a midway failure is false", not SessionStoreWrite(store, session(2, "tok-secret-0002"), invalid))
    coherent = true
    for each entry in reg.flushLog
        if not (entry.token = "tok-secret-0001" and entry.userId = userId(1))
            coherent = false
        end if
    end for
    check("nothing persisted was ever a mixed session", coherent)
    check("and the failed attempt did not flush the half it wrote", reg.flushLog.count() = 1)
    ' The restore itself failing: the session is wiped, never mixed.
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    SessionStoreWrite(store, session(1, "tok-secret-0001"), invalid)
    reg.failAfter = 3
    reg.stickAfterFail = true
    check("a write that cannot even be undone is false", not SessionStoreWrite(store, session(2, "tok-secret-0002"), invalid))
    check("and fails closed: no token beside another session's address", store.Read("token") = "" and SessionStoreRead(store, "0123456789abcdef0123456789abcdef") = invalid)
    ' #139: a full registry, and a half-written state whose path is long and host short: the put-back shrinks before it grows.
    longHost = string(60, "a") + ".example.com"
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    SessionStoreWrite(store, sessionAt(1, "tok-secret-0001", longHost), invalid)
    previous = {}
    for each key in JfSessionKeys()
        previous[key] = store.Read(key)
    end for
    reg.limit = reg.used()
    store.Write("host", "tv.example.com")
    store.Write("subpath", "/" + string(50, "b"))
    SessionStoreRestore(store, previous, session(2, "tok-secret-0002"))
    check("a put-back on a full registry keeps the previous session", store.Read("host") = longHost and store.Read("token") = "tok-secret-0001")
    ' The previous values were not a valid session: a failed write leaves nothing.
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    store.Write("token", "left-over")
    store.Write("host", "elsewhere.example.com")
    reg.failAfter = 2
    check("a failed write over junk is false", not SessionStoreWrite(store, session(1, "tok-secret-0001"), invalid))
    check("and leaves none of the junk or the new values", store.values.count() = 0)
    ' A transient fault with a budget: the previous session is put back, the oldest other account is evicted and the write retried.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(50))
    lineup.Write(choicesKey(3), choicesText(50))
    lineup.Write("order", choicesKey(2) + " " + choicesKey(3))
    reg.limit = reg.used() + sessionBytes("tok-secret-0001") + 200
    reg.failAfter = 2
    store = reg.section("stationbreak.session")
    check("a failure while space is within the overhead margin is retried after one eviction", SessionStoreWrite(store, session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("the session was kept and the oldest other account was given up", SessionStoreRead(store, "0123456789abcdef0123456789abcdef") <> invalid and not lineup.Exists(choicesKey(2)) and lineup.Exists(choicesKey(3)))
    ' A write that fails every time stops after the accounts run out.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(50))
    reg.failAfter = 0
    reg.stickAfterFail = true
    check("a permanently failing write is false in the end", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("and with ample space it cost no other account its choices", lineup.Exists(choicesKey(2)))
    ' A failure that is not about room (ample space, or space that cannot be measured) evicts nothing and fails.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(50))
    reg.failAfter = 2
    check("a transient failure with ample space is false", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("and evicted nothing", lineup.Exists(choicesKey(2)))
    reg = fakeRegistry(100000)
    reg.unknownSpace = true
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(50))
    reg.failAfter = 2
    check("a failure with unmeasurable space is false", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("and evicted nothing either", lineup.Exists(choicesKey(2)))
    ' Headroom just above the margin (slack plus the overhead estimate per key): a fault is not about room, so nothing is evicted.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(50))
    lineup.Write("order", choicesKey(2))
    reg.limit = reg.used() + sessionBytes("tok-secret-0001") + RegistryBudgetSlack() + JfSessionKeys().count() * RegistryBudgetEntryOverhead() + 200
    reg.failAfter = 2
    check("a fault with headroom above the margin is false", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("and evicted nothing for it", lineup.Exists(choicesKey(2)))
    ' At no point of a write is a token stored beside an address that is not its own.
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    SessionStoreWrite(store, sessionAt(1, "tok-secret-0001", "media.example.com"), invalid)
    reg.writeLog = []
    SessionStoreWrite(store, sessionAt(2, "tok-secret-0002", "other.example.com"), invalid)
    pairs = true
    for each entry in reg.writeLog
        if entry.token = "tok-secret-0001" and entry.host <> "media.example.com"
            pairs = false
        end if
        if entry.token = "tok-secret-0002" and entry.host <> "other.example.com"
            pairs = false
        end if
    end for
    check("while a session is replaced no token ever sits beside another session's address", pairs and reg.writeLog.count() > 5)
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    SessionStoreWrite(store, sessionAt(1, "tok-secret-0001", "media.example.com"), invalid)
    reg.writeLog = []
    reg.failAfter = 4
    SessionStoreWrite(store, sessionAt(2, "tok-secret-0002", "other.example.com"), invalid)
    pairs = true
    for each entry in reg.writeLog
        if entry.token = "tok-secret-0001" and entry.host <> "media.example.com"
            pairs = false
        end if
        if entry.token = "tok-secret-0002" and entry.host <> "other.example.com"
            pairs = false
        end if
    end for
    check("nor while a failed write is undone", pairs)
end sub

' A write that could not fit even after every eviction must not cost another account its choices.
sub testNoWastedEviction()
    need = sessionBytes("tok-secret-0001")
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(50))
    lineup.Write(choicesKey(3), choicesText(50))
    lineup.Write("order", choicesKey(2) + " " + choicesKey(3))
    reg.limit = reg.used() + 20
    check("a session that cannot fit even then is refused", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 0)))
    check("and no other account's choices were given up for it", lineup.Exists(choicesKey(2)) and lineup.Exists(choicesKey(3)))
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    check("same for a choices write that cannot keep the reserve", not ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budgetFor(reg, 1, 100000)) and lineup.Exists(choicesKey(2)) and lineup.Exists(choicesKey(3)))
    check("the session needed a size", need > 0)
end sub

sub testOddRegistries()
    ' A registry that answers with something that is not a number: unknown, the write is tried.
    reg = fakeRegistry(100000)
    reg.badSpaceType = true
    check("a non-numeric space is unknown, not an obstacle", RegistrySpace(reg) = -1 and SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 0)))
    check("no registry object is unknown too", RegistrySpace(invalid) = -1)
    ' An evict function that claims success and frees nothing cannot loop forever.
    reg = fakeRegistry(100)
    budget = RegistryBudgetNew(reg, reg.section("stationbreak.lineup"), "", function(section as object, keepKey as string) as boolean
        return true
    end function, function(section as object, keepKey as string) as integer
        return 1000000
    end function, 0)
    check("a runaway evict stops after its cap and says no", not RegistryBudgetMakeRoom(budget, 5000, ""))
end sub

' ---- the library choice (slice 2): one value per account, written whole, "no choice" for anything unreadable, never in the session's way ----

function libId(n as integer) as string
    return string(31, "0") + chr(96 + n)
end function

function manyId(n as integer) as string
    digits = "0123456789abcdef"
    return string(30, "0") + mid(digits, (n \ 16) + 1, 1) + mid(digits, (n mod 16) + 1, 1)
end function

function libKey(n as integer) as string
    return LibraryChoiceKey(serverId(), userId(n))
end function

function sameIds(actual as dynamic, expected as object) as boolean
    if type(actual) <> "roArray" or actual.count() <> expected.count()
        return false
    end if
    for i = 0 to expected.count() - 1
        if actual[i] <> expected[i]
            return false
        end if
    end for
    return true
end function

function libSave(section as object, serverId as dynamic, userId as dynamic, ids as dynamic, registry as dynamic) as boolean
    return LibrarySetupSaveIn(section, serverId, userId, ids, registry) = LibraryChoiceSaved()
end function

function libClear(section as object, serverId as dynamic, userId as dynamic) as boolean
    return LibraryChoiceClear(section, serverId, userId) = LibraryChoiceCleared()
end function

sub testLibraryChoice()
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    ids = [libId(1), libId(2)]
    check("the key is libraries.<server>.<user>", libKey(1) = "libraries." + serverId() + "." + userId(1))
    check("a key needs two canonical ids", LibraryChoiceKey("nope", userId(1)) = invalid and LibraryChoiceKey(serverId(), invalid) = invalid and LibraryChoiceKey(serverId(), ucase(userId(1)) + "A") = invalid)
    ' Exactly what is stored: the format line and one id a line, nothing else.
    check("a write is saved", libSave(lineup, serverId(), userId(1), ids, reg))
    check("the stored text is the format and the ids", lineup.Read(libKey(1)) = "libraries 1" + chr(10) + libId(1) + chr(10) + libId(2) + chr(10))
    check("it reads back, in order", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    check("the only key is that value", reg.section("stationbreak.lineup").GetKeyList().count() = 1)
    check("no token, host or address is in the section", lineup.Read("token") = "" and lineup.Read("host") = "")
    ' Written whole: a second write replaces it; repeats are dropped.
    libSave(lineup, serverId(), userId(1), [libId(3), libId(3), libId(1)], reg)
    check("a second write replaces the whole value", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), [libId(3), libId(1)]))
    ' What cannot be stored is refused and changes nothing.
    for each odd in [invalid, 7, "x", {}, [], [7], ["nope"], [ucase(libId(10))]]
        check("a choice that cannot be stored is refused " + FormatJson(odd), not libSave(lineup, serverId(), userId(1), odd, reg))
    end for
    tooMany = []
    for n = 1 to LibraryChoiceMaxLibraries() + 1
        tooMany.push(manyId(n))
    end for
    check("more than the cap is refused, not cut", not libSave(lineup, serverId(), userId(1), tooMany, reg))
    check("an account that is not canonical is refused", not libSave(lineup, "nope", userId(1), ids, reg))
    check("a refused write left the value as it was", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), [libId(3), libId(1)]))
    ' No choice: absent, empty and every unreadable shape read as invalid, never as a list.
    check("absent is no choice", LibraryChoiceRead(lineup, serverId(), userId(2)) = invalid)
    good = "libraries 1" + chr(10) + libId(1) + chr(10)
    bad = ["", "libraries 1" + chr(10), "libraries 2" + chr(10) + libId(1) + chr(10), libId(1) + chr(10), good + libId(1) + chr(10), good + "nope" + chr(10), good + ucase(libId(2)) + chr(10), "libraries 1" + chr(10) + chr(10), "libraries 1" + chr(10) + libId(1), good + chr(10), good + libId(2) + chr(10) + " ", good + libId(2) + chr(13) + chr(10), good + chr(10) + chr(10)]
    for i = 0 to bad.count() - 1
        lineup.Write(libKey(2), bad[i])
        check("unreadable value " + str(i).trim() + " is no choice", LibraryChoiceRead(lineup, serverId(), userId(2)) = invalid)
    end for
    long = "libraries 1" + chr(10)
    for n = 1 to LibraryChoiceMaxLibraries() + 1
        long = long + manyId(n) + chr(10)
    end for
    lineup.Write(libKey(2), long)
    check("more than the cap stored is no choice", LibraryChoiceRead(lineup, serverId(), userId(2)) = invalid)
    check("a value that is not text is no choice", LibraryChoiceDecode(7) = invalid and LibraryChoiceDecode(invalid) = invalid)
    lineup.Delete(libKey(2))
    ' A corrupt value is recoverable: the first pick writes over it.
    lineup.Write(libKey(2), "junk")
    check("a first pick recovers a corrupt value", libSave(lineup, serverId(), userId(2), ids, reg) and sameIds(LibraryChoiceRead(lineup, serverId(), userId(2)), ids))
    ' Clear: only this account's value; the order list and the channel choices are untouched.
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budgetFor(reg, 1, 0))
    check("clear removes the value", libClear(lineup, serverId(), userId(2)) and LibraryChoiceRead(lineup, serverId(), userId(2)) = invalid)
    check("clear leaves other accounts and the channel choices", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), [libId(3), libId(1)]) and ViewerChoicesRead(lineup, serverId(), userId(1)).count() = 1)
    check("the channel choices' order list and evictable bytes never name a library value", lineup.Read("order") = choicesKey(1) and ViewerChoicesOrder(lineup).count() = 1 and ViewerChoicesEvictable(lineup, "x") = len(choicesKey(1)) + len(lineup.Read(choicesKey(1))))
    check("forgetting the channel choices keeps the library choice", ViewerChoicesForget(lineup, serverId(), userId(1)) and LibraryChoiceRead(lineup, serverId(), userId(1)) <> invalid)
    check("clearing an absent value is fine", libClear(lineup, serverId(), userId(3)))
    check("clear needs a canonical account", not libClear(lineup, "nope", userId(1)))
    ' A sign-out clears the session and nothing of the library choice (SessionStoreClear knows only its own keys).
    SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok"), invalid)
    SessionStoreClear(reg.section("stationbreak.session"))
    check("a sign-out keeps the library choice", LibraryChoiceRead(lineup, serverId(), userId(1)) <> invalid)
    ' The budget: a write keeps the reserve and is refused when it cannot; the session is never starved. The one policy (AccountValuesBudget) decides what goes: another
    ' account's library value first, then the oldest other account's channel choices.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(5000))
    lineup.Write("order", choicesKey(2))
    reg.limit = reg.used() + 3800
    check("a library write short of room with only channel choices to give up saves, by evicting them", libSave(lineup, serverId(), userId(1), ids, reg) and not lineup.Exists(choicesKey(2)) and LibraryChoiceRead(lineup, serverId(), userId(1)) <> invalid)
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(choicesKey(2), choicesText(5000))
    lineup.Write("order", choicesKey(2))
    full = []
    for n = 1 to LibraryChoiceMaxLibraries()
        full.push(manyId(n))
    end for
    lineup.Write(libKey(2), LibraryChoiceEncode(full))
    reg.limit = reg.used() + 3800
    check("a write that keeps the reserve evicts another account's library choice first", libSave(lineup, serverId(), userId(1), ids, reg))
    check("the library choice went, the channel choices stayed, the new one is saved", not lineup.Exists(libKey(2)) and lineup.Exists(choicesKey(2)) and LibraryChoiceRead(lineup, serverId(), userId(1)) <> invalid)
    check("the real reserve is kept, whatever the budget says", reg.GetSpaceAvailable() >= RegistryBudgetReserve())
    reg = fakeRegistry(200)
    before = reg.used()
    check("a write that cannot keep the reserve is refused", not libSave(reg.section("stationbreak.lineup"), serverId(), userId(1), ids, reg))
    check("and nothing changed", reg.used() = before)
    ' What is stored, as the fetch is told: absent (the defaults), chosen, or unreadable (never the defaults).
    stateLine = fakeRegistry(100000).section("stationbreak.lineup")
    check("nothing stored is absent", LibraryChoiceReadState(stateLine, serverId(), userId(1)).state = LibraryChoiceStateAbsent())
    stateLine.Write(libKey(1), LibraryChoiceEncode(ids))
    stored = LibraryChoiceReadState(stateLine, serverId(), userId(1))
    check("a stored choice is chosen, with its ids", stored.state = LibraryChoiceStateChosen() and sameIds(stored.ids, ids))
    for each junk in ["", "junk", "libraries 1" + chr(10), "libraries 1" + chr(10) + libId(1) + chr(10) + libId(1) + chr(10)]
        stateLine.Write(libKey(1), junk)
        check("a stored value that cannot be read is unreadable, not absent: '" + junk + "'", LibraryChoiceReadState(stateLine, serverId(), userId(1)).state = LibraryChoiceStateUnreadable() and LibraryChoiceRead(stateLine, serverId(), userId(1)) = invalid)
    end for
    check("an account that is not canonical is unreadable (fails closed)", LibraryChoiceReadState(stateLine, "nope", userId(1)).state = LibraryChoiceStateUnreadable())
    ' FAIL CLOSED: a keep key that is not a valid account choices key gives up nothing (the library write's own list would list every libraries.* key for "").
    guarded = fakeRegistry(100000)
    guard = guarded.section("stationbreak.lineup")
    libSave(guard, serverId(), userId(1), ids, guarded)
    guard.Write(choicesKey(2), choicesText(100))
    guard.Write("order", choicesKey(2))
    before = guarded.used()
    for each badKey in ["", "junk", "libraries." + serverId() + "." + userId(1), "choices.nope.nope"]
        check("an invalid keep key '" + badKey + "' evicts nothing and counts no bytes", not AccountValuesBudgetEvict(guard, badKey) and AccountValuesBudgetEvictable(guard, badKey) = 0 and guarded.used() = before)
    end for
    check("a valid keep key still evicts", AccountValuesBudgetEvictable(guard, choicesKey(3)) > 0)
    check("a bad account gives no budget at all", AccountValuesBudgetNew(guarded, guard, "nope", userId(1)) = invalid)
    emptyKeep = RegistryBudgetNew(guarded, guard, "", AccountValuesBudgetEvict, AccountValuesBudgetEvictable, RegistryBudgetReserve())
    guarded.limit = guarded.used() + 10
    check("a session write short of room with an empty keep key is refused, and nothing was evicted (the chain guards)", not SessionStoreWrite(guarded.section("stationbreak.session"), session(1, "tok"), emptyKeep) and guarded.used() = before and LibraryChoiceRead(guard, serverId(), userId(1)) <> invalid and guard.Exists(choicesKey(2)))
    check("a channel-choice write for an invalid account writes and evicts nothing", not ViewerChoicesWrite(guard, "nope", userId(1), [{ id: "starter:a", state: "on", numberOverride: invalid }], invalid) and guarded.used() = before)
    ' The shared account key: the same ids under another store's prefix.
    check("an account key is prefix.server.user and needs canonical ids", AccountKey("x", serverId(), userId(1)) = "x." + serverId() + "." + userId(1) and AccountKey("x", "nope", userId(1)) = invalid and AccountKey("x", serverId(), 7) = invalid)
    check("an account key is checked against its prefix", AccountKeyOk(libKey(1), "libraries") and not AccountKeyOk(libKey(1), "choices") and not AccountKeyOk("libraries.a.b", "libraries") and not AccountKeyOk(7, "libraries"))
    check("a key moves to another store's prefix", AccountKeyRekey(choicesKey(1), "choices", "libraries") = libKey(1) and AccountKeyRekey(libKey(1), "choices", "libraries") = invalid)
    ' The registry must be measurable, and the real reserve is kept free.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    check("no registry is refused with no room", LibrarySetupSaveIn(lineup, serverId(), userId(1), ids, invalid) = LibraryChoiceNoRoom() and not lineup.Exists(libKey(1)))
    check("a registry that is not one is refused with no room", LibrarySetupSaveIn(lineup, serverId(), userId(1), ids, 7) = LibraryChoiceNoRoom())
    reg.unknownSpace = true
    check("space that cannot be measured is refused with no room", LibrarySetupSaveIn(lineup, serverId(), userId(1), ids, reg) = LibraryChoiceNoRoom())
    reg.unknownSpace = false
    reg.limit = reg.used() + RegistryBudgetReserve() - 1
    check("a write keeps the real reserve free", LibrarySetupSaveIn(lineup, serverId(), userId(1), ids, reg) = LibraryChoiceNoRoom())
    reg.limit = 100000
    ' This account's own value is never evictable for its own write, and a channel choice never is: with nothing else to give up the write is refused.
    check("an own value exists", libSave(lineup, serverId(), userId(1), ids, reg))
    reg.limit = reg.used() + 100
    check("a write that needs room it cannot make is refused and the own value stays", LibrarySetupSaveIn(lineup, serverId(), userId(1), [libId(4), libId(5)], reg) = LibraryChoiceNoRoom() and sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    reg.limit = 100000
    ' The own value is big and a rewrite is a little short of room: evicting it would make the room, so it is exactly what must not happen.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    firstFull = []
    secondFull = []
    for n = 1 to LibraryChoiceMaxLibraries()
        firstFull.push(manyId(n))
        secondFull.push(manyId(n + 40))
    end for
    libSave(lineup, serverId(), userId(1), firstFull, reg)
    reg.limit = reg.used() + 4000
    check("a rewrite short of room does not evict its own value", LibrarySetupSaveIn(lineup, serverId(), userId(1), secondFull, reg) = LibraryChoiceNoRoom() and sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), firstFull))
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    reg.limit = 100000
    libSave(lineup, serverId(), userId(1), ids, reg)
    ' No account, no budget: a bad account gives NO budget (invalid), and the seam refuses it; a thing that is not a budget is refused as invalid.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    libSave(lineup, serverId(), userId(2), ids, reg)
    usedBefore = reg.used()
    check("a budget for a non-canonical account is invalid", AccountValuesBudgetNew(reg, lineup, "nope", userId(1)) = invalid and AccountValuesBudgetNew(reg, lineup, serverId(), 7) = invalid and AccountValuesBudgetNew(reg, lineup, serverId(), userId(1)) <> invalid)
    check("the seam refuses a bad account as invalid, writing nothing", LibrarySetupSaveIn(lineup, "nope", userId(1), ids, reg) = LibraryChoiceInvalid() and reg.used() = usedBefore)
    good = AccountValuesBudgetNew(reg, lineup, serverId(), userId(1))
    otherAccount = AccountValuesBudgetNew(reg, lineup, serverId(), userId(2))
    check("a budget for ANOTHER account is refused as invalid, nothing written or evicted", LibraryChoiceWrite(lineup, serverId(), userId(1), ids, otherAccount) = LibraryChoiceInvalid() and not lineup.Exists(libKey(1)) and reg.used() = usedBefore and lineup.Exists(libKey(2)))
    check("a budget with an empty or odd keep key is refused as invalid", LibraryChoiceWrite(lineup, serverId(), userId(1), ids, RegistryBudgetNew(reg, lineup, "", AccountValuesBudgetEvict, AccountValuesBudgetEvictable, 0)) = LibraryChoiceInvalid() and LibraryChoiceWrite(lineup, serverId(), userId(1), ids, RegistryBudgetNew(reg, lineup, libKey(1), AccountValuesBudgetEvict, AccountValuesBudgetEvictable, 0)) = LibraryChoiceInvalid())
    for each odd in [invalid, 7, "x", [], {}]
        check("a thing that is not a budget is invalid, nothing written: " + FormatJson(odd), LibraryChoiceWrite(lineup, serverId(), userId(1), ids, odd) = LibraryChoiceInvalid() and reg.used() = usedBefore)
    end for
    for each field in ["registry", "keepKey", "evict", "evictable", "reserve"]
        broken = {}
        for each key in good
            if key <> field
                broken[key] = good[key]
            end if
        end for
        check("a budget without " + field + " is invalid", LibraryChoiceWrite(lineup, serverId(), userId(1), ids, broken) = LibraryChoiceInvalid())
    end for
    badReserve = RegistryBudgetNew(reg, lineup, choicesKey(1), AccountValuesBudgetEvict, AccountValuesBudgetEvictable, 0)
    badReserve.reserve = "4096"
    check("a reserve that is not a whole number is invalid", LibraryChoiceWrite(lineup, serverId(), userId(1), ids, badReserve) = LibraryChoiceInvalid())
    ' RegistryBudgetRebind: the section is replaced, the reserve raised and capped, the rest taken as it is.
    elsewhere = reg.section("somewhere.else")
    small = RegistryBudgetNew(reg, elsewhere, choicesKey(1), AccountValuesBudgetEvict, AccountValuesBudgetEvictable, 10)
    rebound = RegistryBudgetRebind(small, lineup)
    lineup.Write("rebindProbe", "here")
    check("the rebind moves the budget to the section and raises the reserve to the real one", rebound.choices.Read("rebindProbe") = "here" and rebound.reserve = RegistryBudgetReserve() and rebound.keepKey = choicesKey(1))
    huge = RegistryBudgetNew(reg, elsewhere, choicesKey(1), AccountValuesBudgetEvict, AccountValuesBudgetEvictable, 999999)
    check("a reserve above the cap is held to it", RegistryBudgetRebind(huge, lineup).reserve = RegistryBudgetReserveCap() and RegistryBudgetReserveCap() > RegistryBudgetReserve())
    check("a reserve between the real one and the cap is kept", RegistryBudgetRebind(RegistryBudgetNew(reg, elsewhere, choicesKey(1), AccountValuesBudgetEvict, AccountValuesBudgetEvictable, 5000), lineup).reserve = 5000)
    check("the rebind of a thing that is not a budget is invalid", RegistryBudgetRebind(7, lineup) = invalid and RegistryBudgetRebind(invalid, lineup) = invalid)
    lineup.Delete("rebindProbe")
    ' The write evicts from the section it was given, whatever section the budget names.
    wrongSection = RegistryBudgetNew(reg, elsewhere, choicesKey(1), AccountValuesBudgetEvict, AccountValuesBudgetEvictable, 0)
    elsewhere.Write(libKey(3), LibraryChoiceEncode(ids))
    reg.limit = reg.used() + RegistryBudgetReserve() - 10
    LibraryChoiceWrite(lineup, serverId(), userId(1), full, wrongSection)
    check("a budget over another section does not make the write evict from it", elsewhere.Exists(libKey(3)))
    lineup.Delete(libKey(2))
    lineup.Delete(libKey(1))
    reg.limit = 100000
    ' The reason words.
    check("the reason words", LibraryChoiceSaved() = "saved" and LibraryChoiceCleared() = "cleared" and LibraryChoiceInvalid() = "invalid" and LibraryChoiceNoRoom() = "noRoom" and LibraryChoiceFailed() = "failed")
    check("a choice that cannot be stored is invalid", LibrarySetupSaveIn(lineup, serverId(), userId(1), [], reg) = LibraryChoiceInvalid() and LibrarySetupSaveIn(lineup, "nope", userId(1), ids, reg) = LibraryChoiceInvalid())
    check("clear says invalid for a bad account", LibraryChoiceClear(lineup, "nope", userId(1)) = LibraryChoiceInvalid())
    ' The one list of other accounts' library values: junk keys and the kept account never appear.
    lineup.Write("libraries.junk", "x")
    lineup.Write("other", "keep")
    others = LibraryChoiceOtherKeys(lineup, libKey(1))
    check("no other library value yet", others.count() = 0)
    lineup.Write(libKey(2), LibraryChoiceEncode(ids))
    others = LibraryChoiceOtherKeys(lineup, libKey(1))
    check("only the other account's value is listed", others.count() = 1 and others[0] = libKey(2))
    check("a keep key that is no key lists nothing (keep-nothing is not expressible)", LibraryChoiceOtherKeys(lineup, "").count() = 0 and LibraryChoiceOtherKeys(lineup, "junk").count() = 0 and LibraryChoiceOtherKeys(lineup, choicesKey(1)).count() = 0)
    check("and an evict or evictable with it gives up nothing", not LibraryChoiceEvictOther(lineup, "") and LibraryChoiceEvictable(lineup, "") = 0 and lineup.Exists(libKey(2)))
    lineup.Delete("libraries.junk")
    lineup.Delete("other")
    lineup.Delete(libKey(2))
    ' The budget evicts from the section it is given (the caller's own handle), for the account's choices key, with the real reserve.
    probeReg = fakeRegistry(100000)
    probe = probeReg.section("stationbreak.lineup")
    probe.Write("sectionProbe", "same")
    probeBudget = AccountValuesBudgetNew(probeReg, probe, serverId(), userId(1))
    check("the budget names the section it was given, the account's choices key and the real reserve", probeBudget.choices.Read("sectionProbe") = "same" and probeBudget.keepKey = choicesKey(1) and probeBudget.reserve = RegistryBudgetReserve() and probeBudget.registry.limit = probeReg.limit)
    ' A session write that is short of room gives up another account's library choice FIRST (the cheapest data, the composition in AccountValuesBudget.bs), never its own
    ' account's, and the channel choices stay while that is enough.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    many = []
    for n = 1 to 20
        many.push(manyId(n))
    end for
    libSave(lineup, serverId(), userId(2), many, reg)
    libSave(lineup, serverId(), userId(1), ids, reg)
    lineup.Write(choicesKey(3), choicesText(300))
    lineup.Write("order", choicesKey(3))
    sessionKeys = reg.section("stationbreak.session")
    reg.limit = reg.used() + 20
    sessionBudget = AccountValuesBudgetNew(reg, lineup, serverId(), userId(1))
    check("the evictable bytes are the library value and the channel choices", AccountValuesBudgetEvictable(lineup, choicesKey(1)) = len(libKey(2)) + len(lineup.Read(libKey(2))) + len(choicesKey(3)) + len(lineup.Read(choicesKey(3))))
    check("a session write that is short of room succeeds", SessionStoreWrite(sessionKeys, session(1, "tok"), sessionBudget))
    check("another account's library choice went first", not lineup.Exists(libKey(2)))
    check("the signing-in account's library choice and the channel choices stayed", lineup.Exists(libKey(1)) and lineup.Exists(choicesKey(3)))
    check("the channel choices' evictable bytes name only channel choices", ViewerChoicesEvictable(lineup, choicesKey(1)) = len(choicesKey(3)) + len(lineup.Read(choicesKey(3))))
    ' With no other library value the oldest other account's channel choices go.
    lineup.Write(choicesKey(4), choicesText(300))
    lineup.Write("order", choicesKey(3) + " " + choicesKey(4))
    check("with no library value the chain evicts the oldest channel choices", AccountValuesBudgetEvict(lineup, choicesKey(1)) and not lineup.Exists(choicesKey(3)) and lineup.Exists(choicesKey(4)))
    quiet = fakeRegistry(100000).section("stationbreak.lineup")
    quiet.Write(choicesKey(1), choicesText(10))
    quiet.Write(libKey(1), LibraryChoiceEncode(ids))
    check("an evict with only the own account's values says nothing was given up", not AccountValuesBudgetEvict(quiet, choicesKey(1)) and quiet.Exists(choicesKey(1)) and quiet.Exists(libKey(1)))
    check("the keep key of a key that is no account's keeps nothing back", AccountValuesBudgetLibraryKeep("junk") = "" and AccountValuesBudgetLibraryKeep(choicesKey(1)) = libKey(1))
    ' A refused registry write, and a refused flush, leave the account as it was.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    libSave(lineup, serverId(), userId(1), ids, reg)
    reg.stuck = true
    check("a refused write is failed", LibrarySetupSaveIn(lineup, serverId(), userId(1), [libId(5)], reg) = LibraryChoiceFailed())
    reg.stuck = false
    check("the value is as it was", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    reg.flushFails = true
    check("a refused flush is failed", LibrarySetupSaveIn(lineup, serverId(), userId(1), [libId(5)], reg) = LibraryChoiceFailed())
    check("the previous value is put back", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    check("a refused flush of a new account leaves no value", LibrarySetupSaveIn(lineup, serverId(), userId(2), ids, reg) = LibraryChoiceFailed() and not lineup.Exists(libKey(2)))
    check("a refused flush on clear is failed", LibraryChoiceClear(lineup, serverId(), userId(1)) = LibraryChoiceFailed())
    check("and the value is put back", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    check("a refused flush on an evict gives nothing up", not LibraryChoiceEvictOther(lineup, libKey(2)) and sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    check("a refused flush on clearing an absent choice adds none", LibraryChoiceClear(lineup, serverId(), userId(3)) = LibraryChoiceFailed() and not lineup.Exists(libKey(3)))
    reg.flushFails = false
end sub

' The first-visit note's flag (guide parity D4): ONE small value in its own section, "stationbreak.firstvisit", under the key "seen": the account that last saw the note. Bounded
' (no eviction needed), written only when the registry keeps its reserve; no room, no account, or any refusal means NO note (never a nag).
' ---- the "Use my collections" flag (#263): ON is nothing stored, OFF one small value per account, junk reads as ON, other accounts' flags go first ----

function hhKey(n as integer) as string
    return HouseholdFlagKey(serverId(), userId(n))
end function

sub testHouseholdFlag()
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    check("household: the key is household.<server>.<user>", hhKey(1) = "household." + serverId() + "." + userId(1))
    check("household: a key needs two canonical ids", HouseholdFlagKey("nope", userId(1)) = invalid and HouseholdFlagKey(serverId(), invalid) = invalid)
    check("household: nothing stored reads as ON", HouseholdFlagRead(lineup, serverId(), userId(1)))
    check("household: switching OFF is saved", LibrarySetupSaveHouseholdIn(lineup, serverId(), userId(1), false, reg) = HouseholdFlagSaved())
    check("household: the stored text is the format and off", lineup.Read(hhKey(1)) = "household 1" + chr(10) + "off" + chr(10))
    check("household: it reads back OFF", not HouseholdFlagRead(lineup, serverId(), userId(1)))
    check("household: another account is still ON", HouseholdFlagRead(lineup, serverId(), userId(2)))
    check("household: OFF again changes nothing", LibrarySetupSaveHouseholdIn(lineup, serverId(), userId(1), false, reg) = HouseholdFlagSaved() and lineup.GetKeyList().count() = 1)
    check("household: switching ON deletes the value", LibrarySetupSaveHouseholdIn(lineup, serverId(), userId(1), true, reg) = HouseholdFlagSaved() and not lineup.Exists(hhKey(1)) and HouseholdFlagRead(lineup, serverId(), userId(1)))
    check("household: ON with nothing stored writes nothing", LibrarySetupSaveHouseholdIn(lineup, serverId(), userId(1), true, reg) = HouseholdFlagSaved() and lineup.GetKeyList().count() = 0)
    ' Junk is ON, never OFF.
    for each junk in ["", "junk", "household 1", "household 1" + chr(10), "household 1" + chr(10) + "on" + chr(10), "household 1" + chr(10) + "off", "household 2" + chr(10) + "off" + chr(10), "household 1" + chr(10) + "off" + chr(10) + chr(10), "OFF"]
        lineup.Write(hhKey(1), junk)
        check("household: a value that is not exactly the off text reads as ON: '" + junk + "'", HouseholdFlagRead(lineup, serverId(), userId(1)))
    end for
    lineup.Delete(hhKey(1))
    check("household: an account that is not canonical reads as ON and cannot be saved", HouseholdFlagRead(lineup, "nope", userId(1)) and LibrarySetupSaveHouseholdIn(lineup, "nope", userId(1), false, reg) = HouseholdFlagInvalid())
    ' A budget for another account is refused, nothing written.
    other = AccountValuesBudgetNew(reg, lineup, serverId(), userId(2))
    check("household: a budget for another account is invalid", HouseholdFlagWrite(lineup, serverId(), userId(1), false, other) = HouseholdFlagInvalid() and not lineup.Exists(hhKey(1)))
    check("household: a thing that is not a budget is invalid", HouseholdFlagWrite(lineup, serverId(), userId(1), false, 7) = HouseholdFlagInvalid())
    ' A full registry: refused, nothing changed; then room is made from OTHER accounts' flags first.
    tight = fakeRegistry(200)
    check("household: a write that cannot keep the reserve is refused", LibrarySetupSaveHouseholdIn(tight.section("stationbreak.lineup"), serverId(), userId(1), false, tight) = HouseholdFlagNoRoom())
    check("household: and nothing was written", tight.used() = 0)
    ' A write that fails leaves the account as it was.
    flaky = fakeRegistry(100000)
    flaky.flushFails = true
    quiet = flaky.section("stationbreak.lineup")
    check("household: a flush that fails is a failure and the value is gone again", LibrarySetupSaveHouseholdIn(quiet, serverId(), userId(1), false, flaky) = HouseholdFlagFailed() and not quiet.Exists(hhKey(1)))
    ' Eviction: other accounts' flags are given up before anything else, this account's is never.
    crowd = fakeRegistry(100000)
    room = crowd.section("stationbreak.lineup")
    room.Write(hhKey(2), HouseholdFlagOffText())
    room.Write(hhKey(1), HouseholdFlagOffText())
    keep = ViewerChoicesKey(serverId(), userId(1))
    check("household: the other accounts' flags are evictable, this one's is not", HouseholdFlagEvictable(room, HouseholdFlagKey(serverId(), userId(1))) = len(hhKey(2)) + len(HouseholdFlagOffText()))
    check("household: the budget's evictable counts them", AccountValuesBudgetEvictable(room, keep) >= len(hhKey(2)))
    check("household: the budget evicts another account's flag first", AccountValuesBudgetEvict(room, keep) and not room.Exists(hhKey(2)) and room.Exists(hhKey(1)))
    check("household: an empty keep key gives up nothing", HouseholdFlagOtherKeys(room, "").count() = 0 and not HouseholdFlagEvictOther(room, ""))
    ' A flush the registry refuses leaves the stored flag as it was, for an eviction and for a clear (#301).
    stuck = fakeRegistry(100000)
    held = stuck.section("stationbreak.lineup")
    held.Write(hhKey(2), HouseholdFlagOffText())
    held.Write(hhKey(1), HouseholdFlagOffText())
    stuck.flushFails = true
    check("household: an eviction whose flush is refused gives nothing up", not HouseholdFlagEvictOther(held, HouseholdFlagKey(serverId(), userId(1))) and held.Read(hhKey(2)) = HouseholdFlagOffText())
    check("household: a clear whose flush is refused leaves the flag off", not HouseholdFlagClear(held, serverId(), userId(1)) and not HouseholdFlagRead(held, serverId(), userId(1)))
    stuck.flushFails = false
    check("household: the same eviction and clear work once the flush does", HouseholdFlagEvictOther(held, HouseholdFlagKey(serverId(), userId(1))) and not held.Exists(hhKey(2)) and HouseholdFlagClear(held, serverId(), userId(1)) and HouseholdFlagRead(held, serverId(), userId(1)))
    ' A new sign-in clears it.
    check("household: clearing an account's flag leaves the default", HouseholdFlagClear(room, serverId(), userId(1)) and not room.Exists(hhKey(1)) and HouseholdFlagClear(room, serverId(), userId(1)))
    check("household: a key that cannot be made cannot be cleared", not HouseholdFlagClear(room, "nope", userId(1)))
end sub

sub testFirstSync()
    reg = fakeRegistry(100000)
    section = reg.section(FirstSyncSectionName())
    check("first sync: its own section and the key is done", FirstSyncSectionName() = "stationbreak.firstsync" and FirstSyncKey() = "done")
    check("first sync: not done with nothing stored", not FirstSyncDoneIn(section, userId(1)))
    check("first sync: an account that is not canonical is neither marked nor done", not FirstSyncMarkIn(section, reg, "nope") and not FirstSyncMarkIn(section, reg, invalid) and not FirstSyncDoneIn(section, "") and section.GetKeyList().count() = 0)
    check("first sync: a mark stores the user ID alone and reads back done", FirstSyncMarkIn(section, reg, userId(1)) and section.Read("done") = userId(1) and FirstSyncDoneIn(section, userId(1)) and section.GetKeyList().count() = 1)
    full = fakeRegistry(100000)
    fullSection = full.section(FirstSyncSectionName())
    fullSection.Write("done", userId(1))
    full.limit = full.used()
    check("first sync: a flag already there is true without room to write", FirstSyncMarkIn(fullSection, full, userId(1)))
    check("first sync: another account with no room is refused and the old value stays", not FirstSyncMarkIn(fullSection, full, userId(2)) and fullSection.Read("done") = userId(1) and not FirstSyncDoneIn(fullSection, userId(2)))
    check("first sync: another account takes the one slot", FirstSyncMarkIn(section, reg, userId(2)) and FirstSyncDoneIn(section, userId(2)) and not FirstSyncDoneIn(section, userId(1)))
end sub

sub testFirstVisit()
    reg = fakeRegistry(100000)
    section = reg.section(FirstVisitSectionName())
    stamp = "firstvisit." + serverId() + "." + userId(1)
    check("the section is its own and the key is seen", FirstVisitSectionName() = "stationbreak.firstvisit" and FirstVisitKey() = "seen")
    check("the stamp is firstvisit.<server>.<user>", FirstVisitStamp(serverId(), userId(1)) = stamp and FirstVisitStamp("nope", userId(1)) = invalid and FirstVisitStamp(serverId(), invalid) = invalid and FirstVisitStamp(serverId(), ucase(userId(1)) + "A") = invalid)
    check("an account with nothing stored is unseen", FirstVisitUnseen(section, serverId(), userId(1)))
    check("an account that is not canonical is never unseen (no note, no write)", not FirstVisitUnseen(section, "nope", userId(1)) and not FirstVisitUnseen(section, serverId(), invalid))
    check("the first take answers true and stores the stamp", FirstVisitTakeIn(section, reg, serverId(), userId(1)) and section.Read("seen") = stamp)
    check("it is the only key, and the session and choices sections are untouched", section.GetKeyList().count() = 1 and not reg.section("stationbreak.session").Exists("token") and reg.section("stationbreak.lineup").GetKeyList().count() = 0)
    check("the second take is false (seen)", not FirstVisitTakeIn(section, reg, serverId(), userId(1)) and not FirstVisitUnseen(section, serverId(), userId(1)))
    check("another account is unseen: it takes the note and the slot (one value, bounded)", FirstVisitTakeIn(section, reg, serverId(), userId(2)) and section.Read("seen") = "firstvisit." + serverId() + "." + userId(2) and section.GetKeyList().count() = 1)
    check("the first account is unseen again once another took the slot (the known deviation: one value)", FirstVisitUnseen(section, serverId(), userId(1)))
    ' Fail quiet: no note when the flag cannot be saved. The write needs EXACTLY the stamp, the reserve, the slack and (for a new key) the key and its entry overhead free: that much succeeds, one byte less is refused,
    ' for a new key and for an overwrite, so dropping the slack or the overhead from the store's need fails here.
    seenKey = FirstVisitKey()
    needNew = len(stamp) + RegistryBudgetReserve() + RegistryBudgetSlack() + len(seenKey) + RegistryBudgetEntryOverhead()
    exactNew = fakeRegistry(100000)
    exactNew.limit = exactNew.used() + needNew
    check("a new key with exactly the room it needs is taken, and the reserve is still free after it", FirstVisitTakeIn(exactNew.section(FirstVisitSectionName()), exactNew, serverId(), userId(1)) and exactNew.limit - exactNew.used() >= RegistryBudgetReserve())
    oneShortNew = fakeRegistry(100000)
    oneShortNew.limit = oneShortNew.used() + needNew - 1
    check("a new key one byte short of its room is refused and nothing is stored", not FirstVisitTakeIn(oneShortNew.section(FirstVisitSectionName()), oneShortNew, serverId(), userId(1)) and not oneShortNew.section(FirstVisitSectionName()).Exists(seenKey))
    needOver = RegistryBudgetReserve() + RegistryBudgetSlack()
    exactOver = fakeRegistry(100000)
    exactOverSection = exactOver.section(FirstVisitSectionName())
    exactOverSection.Write(seenKey, FirstVisitStamp(serverId(), userId(5)))
    exactOver.limit = exactOver.used() + needOver
    check("an overwrite with exactly the room it needs is taken, and the reserve is still free after it", FirstVisitTakeIn(exactOverSection, exactOver, serverId(), userId(1)) and exactOverSection.Read(seenKey) = stamp and exactOver.limit - exactOver.used() >= RegistryBudgetReserve())
    oneShortOver = fakeRegistry(100000)
    oneShortOverSection = oneShortOver.section(FirstVisitSectionName())
    oneShortOverSection.Write(seenKey, FirstVisitStamp(serverId(), userId(5)))
    oneShortOver.limit = oneShortOver.used() + needOver - 1
    check("an overwrite one byte short of its room is refused and the previous stamp stays", not FirstVisitTakeIn(oneShortOverSection, oneShortOver, serverId(), userId(1)) and oneShortOverSection.Read(seenKey) = FirstVisitStamp(serverId(), userId(5)))
    tight = fakeRegistry(100000)
    tightSection = tight.section(FirstVisitSectionName())
    tight.limit = tight.used() + RegistryBudgetReserve() + 10
    check("a registry far short of the reserve takes nothing and stores nothing", not FirstVisitTakeIn(tightSection, tight, serverId(), userId(1)) and not tightSection.Exists("seen"))
    unmeasured = fakeRegistry(100000)
    unmeasured.unknownSpace = true
    check("space that cannot be measured is refused", not FirstVisitTakeIn(unmeasured.section(FirstVisitSectionName()), unmeasured, serverId(), userId(1)))
    check("no registry, or a thing that is not one, is refused", not FirstVisitTakeIn(section, invalid, serverId(), userId(3)) and not FirstVisitTakeIn(section, 7, serverId(), userId(3)))
    broken = fakeRegistry(100000)
    broken.failAfter = 0
    check("a refused write stores nothing and says no", not FirstVisitTakeIn(broken.section(FirstVisitSectionName()), broken, serverId(), userId(1)) and not broken.section(FirstVisitSectionName()).Exists("seen"))
    flushing = fakeRegistry(100000)
    flushing.flushFails = true
    flushSection = flushing.section(FirstVisitSectionName())
    flushSection.Write("seen", "firstvisit." + serverId() + "." + userId(5))
    check("a refused flush puts the previous value back and says no", not FirstVisitTakeIn(flushSection, flushing, serverId(), userId(1)) and flushSection.Read("seen") = "firstvisit." + serverId() + "." + userId(5))
    freshFlush = fakeRegistry(100000)
    freshFlush.flushFails = true
    check("a refused flush with nothing before leaves nothing", not FirstVisitTakeIn(freshFlush.section(FirstVisitSectionName()), freshFlush, serverId(), userId(1)) and not freshFlush.section(FirstVisitSectionName()).Exists("seen"))
    ' What is stored never holds a secret: the stamp is two canonical ids behind a word.
    check("no token, host or address is in the stamp", instr(1, section.Read("seen"), "token") = 0 and instr(1, section.Read("seen"), "http") = 0)
end sub


' ---- the kept paused place's registry slot (item 6, 6e-2). One value, in its own section, "<owner>:<text>": the owner is the 16 hex digits of the account stamp's fingerprint (so another account never reads it), the text is PausedPlace's.
function ppT0() as double
    return 1760000000000#
end function

function ppText(savedAtMs as double) as dynamic
    block = { startMs: ppT0(), endMs: ppT0() + 3600000#, itemId: "synthetic-item-0001", mediaStartOffsetMs: 0# }
    return PausedPlaceEncode({ channelId: "synthetic-channel-1", block: block, mediaMs: 600000#, savedAtMs: savedAtMs })
end function

sub testPausedPlaceStore()
    savedAt = ppT0() + 600000#
    now = savedAt + 60000#
    text = ppText(savedAt)
    reg = fakeRegistry(100000)
    section = reg.section(PausedPlaceStoreSectionName())
    owner1 = PausedPlaceStoreOwner(serverId(), userId(1))
    check("pp: the section is its own and the key is place", PausedPlaceStoreSectionName() = "stationbreak.pausedplace" and PausedPlaceStoreKey() = "place")
    check("pp: the owner is 16 hex digits, one per account", owner1 <> invalid and len(owner1) = 16 and owner1 <> PausedPlaceStoreOwner(serverId(), userId(2)) and owner1 = PausedPlaceStoreOwner(serverId(), userId(1)))
    check("pp: a non-canonical account has no owner", PausedPlaceStoreOwner("nope", userId(1)) = invalid and PausedPlaceStoreOwner(serverId(), invalid) = invalid)
    check("pp: nothing stored loads nothing", PausedPlaceStoreLoadIn(section, serverId(), userId(1), now) = invalid)
    check("pp: a save stores owner, a colon and the text, in one key", PausedPlaceStoreSaveIn(section, reg, serverId(), userId(1), text, now) and section.Read("place") = owner1 + ":" + text and section.GetKeyList().count() = 1)
    check("pp: the session and choices sections are untouched", not reg.section("stationbreak.session").Exists("token") and reg.section("stationbreak.lineup").GetKeyList().count() = 0)
    check("pp: it loads the text for its own account", PausedPlaceStoreLoadIn(section, serverId(), userId(1), now) = text)
    check("pp: another account loads nothing", PausedPlaceStoreLoadIn(section, serverId(), userId(2), now) = invalid and PausedPlaceStoreLoadIn(section, "nope", userId(1), now) = invalid)
    check("pp: a place older than the hold loads nothing", PausedPlaceStoreLoadIn(section, serverId(), userId(1), savedAt + 3600000# + 1#) = invalid)
    check("pp: a clock behind the save loads nothing", PausedPlaceStoreLoadIn(section, serverId(), userId(1), savedAt - 1#) = invalid)
    ' The same text again costs no write and no flush (a registry write is about 10 ms; debounced writes rely on this).
    flushesBefore = reg.flushLog.count()
    writesBefore = reg.writeLog.count()
    check("pp: the same text again is true and writes nothing", PausedPlaceStoreSaveIn(section, reg, serverId(), userId(1), text, now) and reg.flushLog.count() = flushesBefore and reg.writeLog.count() = writesBefore)
    other = ppText(savedAt + 1000#)
    check("pp: a changed text overwrites the one slot and flushes once", PausedPlaceStoreSaveIn(section, reg, serverId(), userId(1), other, now) and section.Read("place") = owner1 + ":" + other and section.GetKeyList().count() = 1 and reg.flushLog.count() = flushesBefore + 1)
    check("pp: another account takes the slot (one value, bounded)", PausedPlaceStoreSaveIn(section, reg, serverId(), userId(2), text, now) and PausedPlaceStoreLoadIn(section, serverId(), userId(1), now) = invalid and PausedPlaceStoreLoadIn(section, serverId(), userId(2), now) = text)
    ' What is stored is read back through the validator: nothing malformed is ever written.
    check("pp: text that is not a place is refused and nothing is stored", not PausedPlaceStoreSaveIn(reg.section(PausedPlaceStoreSectionName() + "x"), reg, serverId(), userId(1), "not a place", now) and not reg.section(PausedPlaceStoreSectionName() + "x").Exists("place"))
    check("pp: invalid and a number are refused", not PausedPlaceStoreSaveIn(section, reg, serverId(), userId(1), invalid, now) and not PausedPlaceStoreSaveIn(section, reg, serverId(), userId(1), 7, now))
    check("pp: a text from the future is refused", not PausedPlaceStoreSaveIn(section, reg, serverId(), userId(1), text, savedAt - 1#))
    check("pp: a non-canonical account saves nothing", not PausedPlaceStoreSaveIn(section, reg, "nope", userId(1), text, now) and not PausedPlaceStoreSaveIn(section, reg, serverId(), invalid, text, now))
    ' A damaged slot loads nothing, never a partial place.
    damaged = fakeRegistry(100000)
    damagedSection = damaged.section(PausedPlaceStoreSectionName())
    for each bad in ["", "x", owner1, owner1 + ":", owner1 + ":" + "2" + Mid(text, 2), owner1 + "." + text, Left(owner1, 15) + ":" + text, ucase(owner1) + ":" + text, owner1 + ":" + text + "|x", String(400, "a"), chr(0) + text]
        damagedSection.Write("place", bad)
        check("pp: a damaged slot loads nothing (" + str(len(bad)).trim() + " chars)", PausedPlaceStoreLoadIn(damagedSection, serverId(), userId(1), now) = invalid)
    end for
    ' Fail quiet, with the exact room: the reserve, the slack and (for a new key) the key and its entry overhead.
    value = owner1 + ":" + text
    needNew = len(value) + RegistryBudgetReserve() + RegistryBudgetSlack() + len(PausedPlaceStoreKey()) + RegistryBudgetEntryOverhead()
    exactNew = fakeRegistry(100000)
    exactNew.limit = exactNew.used() + needNew
    check("pp: a new key with exactly the room it needs is saved, and the reserve is still free", PausedPlaceStoreSaveIn(exactNew.section(PausedPlaceStoreSectionName()), exactNew, serverId(), userId(1), text, now) and exactNew.limit - exactNew.used() >= RegistryBudgetReserve())
    oneShort = fakeRegistry(100000)
    oneShort.limit = oneShort.used() + needNew - 1
    check("pp: one byte short is refused and nothing is stored", not PausedPlaceStoreSaveIn(oneShort.section(PausedPlaceStoreSectionName()), oneShort, serverId(), userId(1), text, now) and not oneShort.section(PausedPlaceStoreSectionName()).Exists("place"))
    needOver = RegistryBudgetReserve() + RegistryBudgetSlack() + len(owner1 + ":" + other) - len(owner1 + ":" + text)
    overSpace = fakeRegistry(100000)
    overSection = overSpace.section(PausedPlaceStoreSectionName())
    overSection.Write("place", owner1 + ":" + text)
    overSpace.limit = overSpace.used() + needOver
    check("pp: an overwrite with exactly the room it needs is saved", PausedPlaceStoreSaveIn(overSection, overSpace, serverId(), userId(1), other, now) and overSection.Read("place") = owner1 + ":" + other)
    shortSpace = fakeRegistry(100000)
    shortSection = shortSpace.section(PausedPlaceStoreSectionName())
    shortSection.Write("place", owner1 + ":" + text)
    shortSpace.limit = shortSpace.used() + needOver - 1
    check("pp: an overwrite one byte short is refused and the previous place stays", not PausedPlaceStoreSaveIn(shortSection, shortSpace, serverId(), userId(1), other, now) and shortSection.Read("place") = owner1 + ":" + text)
    unmeasured = fakeRegistry(100000)
    unmeasured.unknownSpace = true
    check("pp: space that cannot be measured is refused", not PausedPlaceStoreSaveIn(unmeasured.section(PausedPlaceStoreSectionName()), unmeasured, serverId(), userId(1), text, now))
    check("pp: no registry, or a thing that is not one, is refused", not PausedPlaceStoreSaveIn(section, invalid, serverId(), userId(3), text, now) and not PausedPlaceStoreSaveIn(section, 7, serverId(), userId(3), text, now))
    broken = fakeRegistry(100000)
    broken.failAfter = 0
    check("pp: a refused write stores nothing and says no", not PausedPlaceStoreSaveIn(broken.section(PausedPlaceStoreSectionName()), broken, serverId(), userId(1), text, now) and not broken.section(PausedPlaceStoreSectionName()).Exists("place"))
    flushing = fakeRegistry(100000)
    flushing.flushFails = true
    flushSection = flushing.section(PausedPlaceStoreSectionName())
    flushSection.Write("place", owner1 + ":" + text)
    check("pp: a refused flush puts the previous value back and says no", not PausedPlaceStoreSaveIn(flushSection, flushing, serverId(), userId(1), other, now) and flushSection.Read("place") = owner1 + ":" + text)
    freshFlush = fakeRegistry(100000)
    freshFlush.flushFails = true
    check("pp: a refused flush with nothing before leaves nothing", not PausedPlaceStoreSaveIn(freshFlush.section(PausedPlaceStoreSectionName()), freshFlush, serverId(), userId(1), text, now) and not freshFlush.section(PausedPlaceStoreSectionName()).Exists("place"))
    ' Clear: the slot is deleted and flushed (play, sign-out); clearing nothing is fine and writes nothing.
    clearing = fakeRegistry(100000)
    clearSection = clearing.section(PausedPlaceStoreSectionName())
    PausedPlaceStoreSaveIn(clearSection, clearing, serverId(), userId(1), text, now)
    flushesBefore = clearing.flushLog.count()
    check("pp: clear deletes the slot and flushes", PausedPlaceStoreClearIn(clearSection, clearing) and not clearSection.Exists("place") and clearing.flushLog.count() = flushesBefore + 1)
    flushesBefore = clearing.flushLog.count()
    check("pp: clearing an empty slot writes and flushes nothing", PausedPlaceStoreClearIn(clearSection, clearing) and clearing.flushLog.count() = flushesBefore)
    check("pp: after a clear nothing loads", PausedPlaceStoreLoadIn(clearSection, serverId(), userId(1), now) = invalid)
    ' Clear is only "cleared" when that is on disk: a refused flush, or no registry, means the old place may still be there, so it says no.
    refusing = fakeRegistry(100000)
    refusingSection = refusing.section(PausedPlaceStoreSectionName())
    PausedPlaceStoreSaveIn(refusingSection, refusing, serverId(), userId(1), text, now)
    refusing.flushFails = true
    check("pp: a refused flush on clear says not cleared", not PausedPlaceStoreClearIn(refusingSection, refusing))
    check("pp: and the place is put back", refusingSection.Read("place") = owner1 + ":" + text)
    noRegistry = fakeRegistry(100000)
    noRegistrySection = noRegistry.section(PausedPlaceStoreSectionName())
    PausedPlaceStoreSaveIn(noRegistrySection, noRegistry, serverId(), userId(1), text, now)
    check("pp: clear with no registry says not cleared and leaves the slot", not PausedPlaceStoreClearIn(noRegistrySection, invalid) and noRegistrySection.Exists("place"))
    check("pp: clear with a thing that is not a registry says not cleared", not PausedPlaceStoreClearIn(noRegistrySection, 7) and noRegistrySection.Exists("place"))
    check("pp: clear of an empty slot is true whatever the registry", PausedPlaceStoreClearIn(fakeRegistry(1000).section(PausedPlaceStoreSectionName()), invalid))
    ' Space that cannot be measured is refused even when the slot holds a long value (the room needed is then negative, so only the explicit check refuses it).
    junked = fakeRegistry(100000)
    junkSection = junked.section(PausedPlaceStoreSectionName())
    junkSection.Write("place", String(5000, "a"))
    junked.unknownSpace = true
    check("pp: unmeasurable space is refused with a 5000 character value in the slot", not PausedPlaceStoreSaveIn(junkSection, junked, serverId(), userId(1), text, now) and junkSection.Read("place") = String(5000, "a"))
    emptySlot = fakeRegistry(100000)
    check("pp: an empty slot is empty, one with a place is not", PausedPlaceStoreEmptyIn(emptySlot.section(PausedPlaceStoreSectionName())) and not PausedPlaceStoreEmptyIn(section))
    ' THE COLD LAUNCH as a MODEL of the scene's order over the real policy, store and launch plan (SceneGraph nodes cannot run headless, so the stop condition below is written out here; what ties the scene to it is the runner's pin of the glue and its count of the places that set the kept and leaving flags):
    ' a viewer paused in an earlier run and the slot was saved; this run starts with no place of its own; the session is set, the library load stops the stream (dropLineup -> stopStream), the lineup lands, launchPlace loads.
    launchRegistry = fakeRegistry(100000)
    launchSection = launchRegistry.section(PausedPlaceStoreSectionName())
    check("cold launch: the earlier run's place is saved", PausedPlaceStoreSaveIn(launchSection, launchRegistry, serverId(), userId(1), text, now))
    runKept = false
    runLeaving = false
    ' the stream is stopped by the library load before the lineup lands: nothing of this run is kept, so nothing is cleared
    if PausedPlaceStopClears(runKept, runLeaving)
        PausedPlaceStoreClearIn(launchSection, launchRegistry)
    end if
    check("cold launch: the library load's stop leaves the slot as it was", launchSection.Read("place") = owner1 + ":" + text)
    launchText = PausedPlaceStoreLoadIn(launchSection, serverId(), userId(1), now)
    launchLineup = [{ id: "synthetic-channel-1", number: 1, name: "Synthetic", days: [{ startMs: ppT0(), endMs: ppT0() + 86400000#, blocks: [{ startMs: ppT0(), endMs: ppT0() + 3600000#, itemId: "synthetic-item-0001", mediaStartOffsetMs: 0# }] }] }]
    launchPlan = PausedPlaceLaunch(launchText, PausedPlaceStoreEmptyIn(launchSection), launchLineup, now, { items: { "synthetic-item-0001": { title: "Synthetic" } } })
    check("cold launch: the seeded slot restores on its channel at its place", launchPlan.action = "restore" and launchPlan.channel.id = "synthetic-channel-1" and launchPlan.place.mediaMs = 600000#)
    ' A clear that is not on disk keeps the place "kept": the scene sets kept = not PausedPlaceStoreClear(), so a later stop tries again and clears it.
    refusing = fakeRegistry(100000)
    refusingSection = refusing.section(PausedPlaceStoreSectionName())
    PausedPlaceStoreSaveIn(refusingSection, refusing, serverId(), userId(1), text, now)
    refusing.flushFails = true
    kept = true
    if PausedPlaceStopClears(kept, false)
        kept = not PausedPlaceStoreClearIn(refusingSection, refusing)
    end if
    check("kept: a clear whose flush is refused leaves the place kept", kept)
    refusing.flushFails = false
    if PausedPlaceStopClears(kept, false)
        kept = not PausedPlaceStoreClearIn(refusingSection, refusing)
    end if
    check("kept: the next stop clears it for real and the place is no longer kept", not kept and PausedPlaceStoreEmptyIn(refusingSection))
    ' a run that restored (or saved) a place holds it, and stopping its stream clears it; leaving the app does not
    runKept = true
    if PausedPlaceStopClears(runKept, runLeaving)
        PausedPlaceStoreClearIn(launchSection, launchRegistry)
    end if
    check("running: stopping the stream of a run that holds the place clears the slot", PausedPlaceStoreEmptyIn(launchSection))
    PausedPlaceStoreSaveIn(launchSection, launchRegistry, serverId(), userId(1), text, now)
    runLeaving = true
    if PausedPlaceStopClears(runKept, runLeaving)
        PausedPlaceStoreClearIn(launchSection, launchRegistry)
    end if
    check("leaving: the guide's Exit keeps the place for its hour", launchSection.Read("place") = owner1 + ":" + text)
    ' A refused flush whose put-back is also refused must not leave the new value in the slot: it is deleted.
    stuck = fakeRegistry(100000)
    stuckSection = stuck.section(PausedPlaceStoreSectionName())
    stuckSection.Write("place", owner1 + ":" + text)
    stuck.flushFails = true
    stuck.failAfter = 1
    check("pp: a refused flush then a refused put-back leaves no new value", not PausedPlaceStoreSaveIn(stuckSection, stuck, serverId(), userId(1), other, now) and stuckSection.Read("place") <> owner1 + ":" + other)
    ' The clock must be a number: invalid or text is refused, never a crash at a cold start.
    check("pp: a save with no clock is refused", not PausedPlaceStoreSaveIn(section, reg, serverId(), userId(1), text, invalid) and not PausedPlaceStoreSaveIn(section, reg, serverId(), userId(1), text, "now"))
    check("pp: a load with no clock loads nothing", PausedPlaceStoreLoadIn(section, serverId(), userId(2), invalid) = invalid and PausedPlaceStoreLoadIn(section, serverId(), userId(2), "now") = invalid)
    check("pp: a clock of any number type is read (Integer, LongInteger, Float, boxed)", PausedPlaceStoreLoadIn(section, serverId(), userId(2), now) = text and PausedPlaceStoreLoadIn(section, serverId(), userId(2), 1760000660000&) = text and PausedPlaceStoreLoadIn(section, serverId(), userId(2), box(now)) = text)
    ' What is stored never holds a secret, a title or an address.
    stored = section.Read("place")
    check("pp: no token, host, address or item id is in the value", instr(1, stored, "token") = 0 and instr(1, stored, "http") = 0 and instr(1, stored, "synthetic-item") = 0 and instr(1, stored, serverId()) = 0 and instr(1, stored, userId(2)) = 0)
end sub
