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

function accountKey(n as integer) as string
    return ViewerChoicesKey(serverId(), userId(n))
end function

function choicesText(size as integer) as string
    return "choices 1" + chr(10) + string(size, "a")
end function

' The session store's section and the choices' section of one registry, and a budget over them for the account `n` (the one never evicted).
function budgetFor(reg as object, n as integer, reserve as integer) as object
    return RegistryBudgetNew(reg, reg.section("stationbreak.lineup"), accountKey(n), ViewerChoicesEvictOldest, ViewerChoicesEvictable, reserve)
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
    print "DONE " + str(m.total).trim() + " checks, " + str(m.failed).trim() + " failed"
end sub

sub testSessionWrite()
    need = sessionBytes("tok-secret-0001")
    check("the session has a size", need > 100)
    ' Room enough: written, nothing evicted.
    reg = fakeRegistry(need + 600)
    reg.section("stationbreak.lineup").Write(accountKey(2), choicesText(100))
    store = reg.section("stationbreak.session")
    check("a session write with room succeeds", SessionStoreWrite(store, session(1, "tok-secret-0001"), budgetFor(reg, 1, 0)))
    check("and nothing was evicted", reg.section("stationbreak.lineup").Exists(accountKey(2)))
    ' A registry the choices have filled: the OLDEST other account is evicted, the current account's choices stay, the session is kept.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(accountKey(2), choicesText(100))
    lineup.Write(accountKey(3), choicesText(100))
    lineup.Write(accountKey(1), choicesText(80))
    lineup.Write("order", accountKey(2) + " " + accountKey(3) + " " + accountKey(1))
    reg.limit = reg.used() + need - 40
    store = reg.section("stationbreak.session")
    check("the registry is too full for the session", reg.GetSpaceAvailable() < need)
    ok = SessionStoreWrite(store, session(1, "tok-secret-0001"), budgetFor(reg, 1, 0))
    check("a full registry still keeps the session", ok)
    check("the session reads back", SessionStoreRead(store, "0123456789abcdef0123456789abcdef") <> invalid)
    check("the oldest other account was evicted first", not lineup.Exists(accountKey(2)))
    check("the current account's choices were never evicted", lineup.Exists(accountKey(1)))
    check("only as many as needed were evicted", lineup.Exists(accountKey(3)))
    ' Legacy values (in no order list) are older than any listed one.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(accountKey(2), choicesText(100))
    lineup.Write(accountKey(3), choicesText(100))
    lineup.Write(accountKey(1), choicesText(80))
    lineup.Write("order", accountKey(3) + " " + accountKey(1))
    reg.limit = reg.used() + need - 40
    SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 0))
    check("a value in no order list is evicted before a listed one", not lineup.Exists(accountKey(2)) and lineup.Exists(accountKey(3)))
    ' Nothing evictable and still no room: false, and the PREVIOUS valid session is untouched.
    reg = fakeRegistry(100000)
    store = reg.section("stationbreak.session")
    check("an old session is written", SessionStoreWrite(store, session(1, "tok-secret-0001"), invalid))
    reg.section("stationbreak.lineup").Write(accountKey(1), choicesText(20))
    reg.limit = reg.used() + 40
    longer = "tok-secret-0001" + string(200, "z")
    check("a session that cannot fit is refused", not SessionStoreWrite(store, session(1, longer), budgetFor(reg, 1, 0)))
    kept = SessionStoreRead(store, "0123456789abcdef0123456789abcdef")
    check("the previous session was not cleared", kept <> invalid and kept.token = "tok-secret-0001")
    check("the current account's choices were not evicted", reg.section("stationbreak.lineup").Exists(accountKey(1)))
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
    check("and the account is last in the order list", lineup.Read("order") = accountKey(1))
    check("a second account goes after it", ViewerChoicesWrite(lineup, serverId(), userId(2), choices, budgetFor(reg, 2, 0)) and lineup.Read("order") = accountKey(1) + " " + accountKey(2))
    check("writing the first again moves it to the end", ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budget) and lineup.Read("order") = accountKey(2) + " " + accountKey(1))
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
    check("a fourth account evicts the oldest", not lineup.Exists(accountKey(1)) and lineup.Exists(accountKey(2)) and lineup.Exists(accountKey(4)))
    check("the order list names the three kept", lineup.Read("order") = accountKey(2) + " " + accountKey(3) + " " + accountKey(4))
end sub

sub testForget()
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budgetFor(reg, 1, 0))
    ViewerChoicesWrite(lineup, serverId(), userId(2), choices, budgetFor(reg, 2, 0))
    check("forget removes the value and its place in the order", ViewerChoicesForget(lineup, serverId(), userId(1)) and not lineup.Exists(accountKey(1)) and lineup.Read("order") = accountKey(2))
    ViewerChoicesForget(lineup, serverId(), userId(2))
    check("forgetting the last account leaves no order value", not lineup.Exists("order"))
    ' An order value with junk in it reads as no order (and never as part of one).
    lineup.Write("order", "choices.x.y junk " + accountKey(2))
    lineup.Write(accountKey(2), choicesText(10))
    check("junk in the order list is ignored", ViewerChoicesOrder(lineup).count() = 1)
end sub

sub testReserve()
    ' A choices write that would leave less than the reserve evicts older accounts first, never its own.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(accountKey(2), choicesText(250))
    lineup.Write(accountKey(3), choicesText(250))
    lineup.Write("order", accountKey(2) + " " + accountKey(3))
    reg.limit = reg.used() + 400
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    check("a write that keeps the reserve evicts the oldest other account", ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budgetFor(reg, 1, 400)))
    check("the oldest was evicted, the newer kept", not lineup.Exists(accountKey(2)) and lineup.Exists(accountKey(3)))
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
    lineup.Write(accountKey(2), choicesText(50))
    lineup.Write(accountKey(3), choicesText(50))
    lineup.Write("order", accountKey(2) + " " + accountKey(3))
    reg.limit = reg.used() + sessionBytes("tok-secret-0001") + 200
    reg.failAfter = 2
    store = reg.section("stationbreak.session")
    check("a failure while space is within the overhead margin is retried after one eviction", SessionStoreWrite(store, session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("the session was kept and the oldest other account was given up", SessionStoreRead(store, "0123456789abcdef0123456789abcdef") <> invalid and not lineup.Exists(accountKey(2)) and lineup.Exists(accountKey(3)))
    ' A write that fails every time stops after the accounts run out.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(accountKey(2), choicesText(50))
    reg.failAfter = 0
    reg.stickAfterFail = true
    check("a permanently failing write is false in the end", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("and with ample space it cost no other account its choices", lineup.Exists(accountKey(2)))
    ' A failure that is not about room (ample space, or space that cannot be measured) evicts nothing and fails.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(accountKey(2), choicesText(50))
    reg.failAfter = 2
    check("a transient failure with ample space is false", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("and evicted nothing", lineup.Exists(accountKey(2)))
    reg = fakeRegistry(100000)
    reg.unknownSpace = true
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(accountKey(2), choicesText(50))
    reg.failAfter = 2
    check("a failure with unmeasurable space is false", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("and evicted nothing either", lineup.Exists(accountKey(2)))
    ' Headroom just above the margin (slack plus the overhead estimate per key): a fault is not about room, so nothing is evicted.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(accountKey(2), choicesText(50))
    lineup.Write("order", accountKey(2))
    reg.limit = reg.used() + sessionBytes("tok-secret-0001") + RegistryBudgetSlack() + JfSessionKeys().count() * RegistryBudgetEntryOverhead() + 200
    reg.failAfter = 2
    check("a fault with headroom above the margin is false", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 4096)))
    check("and evicted nothing for it", lineup.Exists(accountKey(2)))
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
    lineup.Write(accountKey(2), choicesText(50))
    lineup.Write(accountKey(3), choicesText(50))
    lineup.Write("order", accountKey(2) + " " + accountKey(3))
    reg.limit = reg.used() + 20
    check("a session that cannot fit even then is refused", not SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok-secret-0001"), budgetFor(reg, 1, 0)))
    check("and no other account's choices were given up for it", lineup.Exists(accountKey(2)) and lineup.Exists(accountKey(3)))
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    check("same for a choices write that cannot keep the reserve", not ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budgetFor(reg, 1, 100000)) and lineup.Exists(accountKey(2)) and lineup.Exists(accountKey(3)))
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

sub testLibraryChoice()
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    ids = [libId(1), libId(2)]
    check("the key is libraries.<server>.<user>", libKey(1) = "libraries." + serverId() + "." + userId(1))
    check("a key needs two canonical ids", LibraryChoiceKey("nope", userId(1)) = invalid and LibraryChoiceKey(serverId(), invalid) = invalid and LibraryChoiceKey(serverId(), ucase(userId(1)) + "A") = invalid)
    ' Exactly what is stored: the format line and one id a line, nothing else.
    check("a write is saved", LibraryChoiceWrite(lineup, serverId(), userId(1), ids, budgetFor(reg, 1, 400)))
    check("the stored text is the format and the ids", lineup.Read(libKey(1)) = "libraries 1" + chr(10) + libId(1) + chr(10) + libId(2) + chr(10))
    check("it reads back, in order", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    check("the only key is that value", reg.section("stationbreak.lineup").GetKeyList().count() = 1)
    check("no token, host or address is in the section", lineup.Read("token") = "" and lineup.Read("host") = "")
    ' Written whole: a second write replaces it; repeats are dropped.
    LibraryChoiceWrite(lineup, serverId(), userId(1), [libId(3), libId(3), libId(1)], budgetFor(reg, 1, 400))
    check("a second write replaces the whole value", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), [libId(3), libId(1)]))
    ' What cannot be stored is refused and changes nothing.
    for each odd in [invalid, 7, "x", {}, [], [7], ["nope"], [ucase(libId(10))]]
        check("a choice that cannot be stored is refused " + FormatJson(odd), not LibraryChoiceWrite(lineup, serverId(), userId(1), odd, budgetFor(reg, 1, 0)))
    end for
    tooMany = []
    for n = 1 to LibraryChoiceMaxLibraries() + 1
        tooMany.push(manyId(n))
    end for
    check("more than the cap is refused, not cut", not LibraryChoiceWrite(lineup, serverId(), userId(1), tooMany, budgetFor(reg, 1, 0)))
    check("an account that is not canonical is refused", not LibraryChoiceWrite(lineup, "nope", userId(1), ids, budgetFor(reg, 1, 0)))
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
    check("a first pick recovers a corrupt value", LibraryChoiceWrite(lineup, serverId(), userId(2), ids, budgetFor(reg, 1, 0)) and sameIds(LibraryChoiceRead(lineup, serverId(), userId(2)), ids))
    ' Clear: only this account's value; the order list and the channel choices are untouched.
    choices = [{ id: "starter:a", state: "on", numberOverride: invalid }]
    ViewerChoicesWrite(lineup, serverId(), userId(1), choices, budgetFor(reg, 1, 0))
    check("clear removes the value", LibraryChoiceClear(lineup, serverId(), userId(2)) and LibraryChoiceRead(lineup, serverId(), userId(2)) = invalid)
    check("clear leaves other accounts and the channel choices", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), [libId(3), libId(1)]) and ViewerChoicesRead(lineup, serverId(), userId(1)).count() = 1)
    check("the channel choices' order list never names a library value", lineup.Read("order") = accountKey(1) and ViewerChoicesOrder(lineup).count() = 1 and ViewerChoicesEvictable(lineup, "x") = len(accountKey(1)) + len(lineup.Read(accountKey(1))) + len(libKey(1)) + len(lineup.Read(libKey(1))))
    check("forgetting the channel choices keeps the library choice", ViewerChoicesForget(lineup, serverId(), userId(1)) and LibraryChoiceRead(lineup, serverId(), userId(1)) <> invalid)
    check("clearing an absent value is fine", LibraryChoiceClear(lineup, serverId(), userId(3)))
    check("clear needs a canonical account", not LibraryChoiceClear(lineup, "nope", userId(1)))
    ' A sign-out clears the session and nothing of the library choice (SessionStoreClear knows only its own keys).
    SessionStoreWrite(reg.section("stationbreak.session"), session(1, "tok"), invalid)
    SessionStoreClear(reg.section("stationbreak.session"))
    check("a sign-out keeps the library choice", LibraryChoiceRead(lineup, serverId(), userId(1)) <> invalid)
    ' The cap: only three accounts keep a value.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    check("the cap is three accounts", LibraryChoiceMaxAccounts() = 3)
    for n = 1 to 5
        check("account " + str(n).trim() + " saves", LibraryChoiceWrite(lineup, serverId(), userId(n), ids, budgetFor(reg, n, 0)))
    end for
    kept = 0
    for n = 1 to 5
        if LibraryChoiceRead(lineup, serverId(), userId(n)) <> invalid
            kept = kept + 1
        end if
    end for
    check("only three accounts keep a value", kept = 3)
    check("the account just written is kept", LibraryChoiceRead(lineup, serverId(), userId(5)) <> invalid)
    ' The budget: a write keeps the reserve (evicting older accounts' channel choices first) and is refused when it cannot; the session is never starved.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    lineup.Write(accountKey(2), choicesText(5000))
    lineup.Write("order", accountKey(2))
    reg.limit = reg.used() + 3800
    check("a write that cannot keep the reserve without a channel choice is refused", not LibraryChoiceWrite(lineup, serverId(), userId(1), ids, budgetFor(reg, 1, 400)))
    check("another account's channel choices are never evicted for it", lineup.Exists(accountKey(2)) and not lineup.Exists(libKey(1)))
    full = []
    for n = 1 to LibraryChoiceMaxLibraries()
        full.push(manyId(n))
    end for
    lineup.Write(libKey(2), LibraryChoiceEncode(full))
    reg.limit = reg.used() + 3800
    check("a write that keeps the reserve evicts another account's library choice", LibraryChoiceWrite(lineup, serverId(), userId(1), ids, budgetFor(reg, 1, 400)))
    check("the library choice went, the channel choices stayed, the new one is saved", not lineup.Exists(libKey(2)) and lineup.Exists(accountKey(2)) and LibraryChoiceRead(lineup, serverId(), userId(1)) <> invalid)
    check("the real reserve is kept, whatever the budget says", reg.GetSpaceAvailable() >= RegistryBudgetReserve())
    reg = fakeRegistry(200)
    before = reg.used()
    check("a write that cannot keep the reserve is refused", not LibraryChoiceWrite(reg.section("stationbreak.lineup"), serverId(), userId(1), ids, budgetFor(reg, 1, 480)))
    check("and nothing changed", reg.used() = before)
    ' The budget is required, and the free space must be measurable.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    check("no budget is refused", not LibraryChoiceWrite(lineup, serverId(), userId(1), ids, invalid) and not lineup.Exists(libKey(1)))
    check("a budget that is not a budget is refused", not LibraryChoiceWrite(lineup, serverId(), userId(1), ids, 7))
    reg.unknownSpace = true
    check("space that cannot be measured is refused", not LibraryChoiceWrite(lineup, serverId(), userId(1), ids, budgetFor(reg, 1, 0)))
    reg.unknownSpace = false
    ' A reserve of 0 asks for the real one: with less room than that the write is refused.
    reg.limit = reg.used() + RegistryBudgetReserve() - 1
    check("a budget reserve of 0 still keeps the real reserve", not LibraryChoiceWrite(lineup, serverId(), userId(1), ids, budgetFor(reg, 1, 0)))
    reg.limit = 100000
    ' The keep key and the section are never trusted from the budget: a wrong or empty keepKey never makes this account's own value evictable.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    check("an own value exists", LibraryChoiceWrite(lineup, serverId(), userId(1), ids, budgetFor(reg, 1, 0)))
    reg.limit = reg.used() + 100
    for each keep in ["", accountKey(2), accountKey(1), "junk"]
        wrong = RegistryBudgetNew(reg, reg.section("somewhere.else"), keep, ViewerChoicesEvictOldest, ViewerChoicesEvictable, 0)
        check("a budget with keepKey '" + keep + "' cannot make the own value evictable", not LibraryChoiceWrite(lineup, serverId(), userId(1), [libId(4), libId(5)], wrong) and sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    end for
    reg.limit = 100000
    ' Junk keys that start libraries. are removed by a write; other keys stay.
    lineup.Write("libraries.junk", "x")
    lineup.Write("libraries." + serverId(), "x")
    lineup.Write("other", "keep")
    check("a write saves", LibraryChoiceWrite(lineup, serverId(), userId(1), ids, budgetFor(reg, 1, 0)))
    check("junk libraries.* keys are removed, other keys stay", not lineup.Exists("libraries.junk") and not lineup.Exists("libraries." + serverId()) and lineup.Exists("other") and lineup.Exists(libKey(1)))
    ' A session write that is short of room evicts another account's library choice first (the cheapest data), never its own account's.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    many = []
    for n = 1 to 20
        many.push(manyId(n))
    end for
    LibraryChoiceWrite(lineup, serverId(), userId(2), many, budgetFor(reg, 2, 0))
    LibraryChoiceWrite(lineup, serverId(), userId(1), ids, budgetFor(reg, 1, 0))
    lineup.Write(accountKey(3), choicesText(300))
    lineup.Write("order", accountKey(3))
    sessionKeys = reg.section("stationbreak.session")
    reg.limit = reg.used() + 20
    check("a session write that is short of room succeeds", SessionStoreWrite(sessionKeys, session(1, "tok"), budgetFor(reg, 1, RegistryBudgetReserve())))
    check("another account's library choice went first", not lineup.Exists(libKey(2)))
    check("the signing-in account's library choice and the channel choices stayed", lineup.Exists(libKey(1)) and lineup.Exists(accountKey(3)))
    check("the evictable bytes name the library values", ViewerChoicesEvictable(lineup, accountKey(1)) = len(accountKey(3)) + len(lineup.Read(accountKey(3))))
    ' A refused registry write, and a refused flush, leave the account as it was.
    reg = fakeRegistry(100000)
    lineup = reg.section("stationbreak.lineup")
    LibraryChoiceWrite(lineup, serverId(), userId(1), ids, budgetFor(reg, 1, 0))
    reg.stuck = true
    check("a refused write is false", not LibraryChoiceWrite(lineup, serverId(), userId(1), [libId(5)], budgetFor(reg, 1, 0)))
    reg.stuck = false
    check("the value is as it was", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    reg.flushFails = true
    check("a refused flush is false", not LibraryChoiceWrite(lineup, serverId(), userId(1), [libId(5)], budgetFor(reg, 1, 0)))
    check("the previous value is put back", sameIds(LibraryChoiceRead(lineup, serverId(), userId(1)), ids))
    check("a refused flush of a new account leaves no value", not LibraryChoiceWrite(lineup, serverId(), userId(2), ids, budgetFor(reg, 1, 0)) and not lineup.Exists(libKey(2)))
    check("a refused flush on clear is false", not LibraryChoiceClear(lineup, serverId(), userId(1)))
    reg.flushFails = false
end sub
