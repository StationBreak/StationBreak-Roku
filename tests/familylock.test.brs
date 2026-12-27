' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Family Mode's rules and store (#264).

sub FamilyCheckThat(ok as boolean, label as string)
    if ok
        m.passed = m.passed + 1
    else
        m.failed = m.failed + 1
        print "FAIL "; label
    end if
end sub

sub Main()
    m.passed = 0
    m.failed = 0

    off = FamilyRecordDefault()
    FamilyCheckThat(FamilyAllows(off, 500), "with the lock off every channel shows")
    lock = FamilyRecordDefault()
    lock.on = true
    FamilyCheckThat(FamilyAllows(lock, 33) and not FamilyAllows(lock, 34), "tots reaches 33")
    lock.cap = "kids"
    FamilyCheckThat(FamilyAllows(lock, 66) and not FamilyAllows(lock, 67), "kids reaches 66")
    lock.cap = "teens"
    FamilyCheckThat(FamilyAllows(lock, 99) and not FamilyAllows(lock, 100), "teens reaches 99")
    lock.cap = "odd"
    FamilyCheckThat(not FamilyAllows(lock, 34) and not FamilyAllows(lock, 0), "an unknown cap is the narrowest, and no number is hidden")

    FamilyCheckThat(FamilyPinValid("0429") and not FamilyPinValid("429") and not FamilyPinValid("12a4") and not FamilyPinValid("12345"), "a PIN is four digits")
    FamilyCheckThat(FamilyLockoutSeconds(4) = 0 and FamilyLockoutSeconds(5) = 30 and FamilyLockoutSeconds(10) = 60 and FamilyLockoutSeconds(15) = 120 and FamilyLockoutSeconds(100) = 3600, "lockouts double up to an hour")

    FamilyCheckThat(FamilyAttempt(off, 100).result = "nopin", "no PIN, nothing to check")
    held = FamilyRecordDefault()
    held.hash = "h"
    held.failures = 3
    attempt = FamilyAttempt(held, 1000)
    FamilyCheckThat(attempt.result = "go" and attempt.record.failures = 4 and held.failures = 3, "the attempt is counted before the check, on a copy")
    settled = FamilySettle(attempt.record, false)
    FamilyCheckThat(settled.result = "wrong" and settled.triesLeft = 1, "one try left")
    attempt = FamilyAttempt(settled.record, 1000)
    settled = FamilySettle(attempt.record, false)
    FamilyCheckThat(settled.result = "locked" and settled.waitSeconds = 30, "the fifth wrong PIN locks")
    locked = FamilyAttempt(settled.record, 1010)
    FamilyCheckThat(locked.result = "locked" and locked.waitSeconds = 20 and locked.record.failures = 5, "a locked pad checks nothing and counts nothing")
    back = FamilyAttempt(settled.record, 500)
    FamilyCheckThat(back.result = "locked" and back.waitSeconds = 30 and back.record.lockedUntil = 530, "a clock set back starts the lockout again")
    after = FamilyAttempt(settled.record, 1031)
    FamilyCheckThat(after.result = "go" and after.record.lockedUntil = 0, "it ends on time and is forgotten")
    right = FamilySettle(after.record, true)
    FamilyCheckThat(right.result = "ok" and right.record.failures = 0 and right.record.lockedUntil = 0, "a right PIN clears the count")

    section = {
        values: {},
        Read: function(key as string) as string
            if m.values.doesExist(key) then return m.values[key]
            return ""
        end function,
        Write: function(key as string, value as string) as boolean
            m.values[key] = value
            return true
        end function,
        Delete: function(key as string) as boolean
            m.values.delete(key)
            return true
        end function,
        Flush: function() as boolean
            return true
        end function
    }
    registry = { GetSpaceAvailable: function() as integer
            return 16000
        end function
    }
    FamilyCheckThat(FamilyLockRead(section).on = false, "nothing saved is the lock off")
    saved = FamilyRecordDefault()
    saved.on = true
    saved.cap = "kids"
    saved.salt = "s"
    saved.hash = "h"
    FamilyCheckThat(FamilyLockWrite(section, registry, saved), "the record saves")
    loaded = FamilyLockRead(section)
    FamilyCheckThat(loaded.on and loaded.cap = "kids" and loaded.hash = "h", "and reads back")
    section.values["lock"] = "not json"
    closed = FamilyLockRead(section)
    FamilyCheckThat(closed.on and closed.cap = "tots" and closed.hash = "", "a record that cannot be read fails closed")
    for each bad in ["{""on"":false}", "{""on"":""no"",""cap"":""kids"",""salt"":""s"",""hash"":""h"",""failures"":0,""lockedAt"":0,""lockedUntil"":0}", "{""on"":false,""cap"":3,""salt"":""s"",""hash"":""h"",""failures"":0,""lockedAt"":0,""lockedUntil"":0}"]
        section.values["lock"] = bad
        closed = FamilyLockRead(section)
        FamilyCheckThat(closed.on and closed.cap = "tots", "a record with a missing or wrong field fails closed: " + bad)
    end for

    digest = {
        Setup: function(algorithm as string) as integer
            m.algorithm = algorithm
            return 0
        end function,
        Process: function(bytes as object) as string
            return m.algorithm + " " + bytes.ToAsciiString()
        end function
    }
    FamilyCheckThat(FamilyPinHash(digest, "salt", "1234") = "sha256 salt:1234", "the PIN is hashed with its salt")

    lock = FamilyRecordDefault()
    lineup = { channels: [{ id: "a", number: 5, hidden: invalid }, { id: "b", number: 40, hidden: invalid }, { id: "c", number: 120, hidden: invalid }, { id: "d", number: 7, hidden: "EmptyToday" }], items: {} }
    model = { originMs: 1#, rows: [{ channelId: "a", number: 5 }, { channelId: "b", number: 40 }, { channelId: "c", number: 120 }] }
    FamilyCheckThat(FamilyShownLineup(lineup, lock).channels[1].hidden = invalid and FamilyShownModel(model, lock).rows.count() = 3, "with the lock off nothing is filtered")
    lock.on = true
    lock.cap = "kids"
    shown = FamilyShownLineup(lineup, lock).channels
    FamilyCheckThat(shown[0].hidden = invalid and shown[1].hidden = invalid and shown[2].hidden = "FamilyLock" and shown[3].hidden = "EmptyToday" and lineup.channels[2].hidden = invalid, "channels above the cap are hidden in a copy, others keep their reason")
    lock.cap = "tots"
    rows = FamilyShownModel(model, lock).rows
    FamilyCheckThat(rows.count() = 1 and rows[0].channelId = "a" and model.rows.count() = 3, "the guide keeps only the rows within the cap")
    FamilyCheckThat(FamilyShownLineup(invalid, lock) = invalid and FamilyShownModel(invalid, lock) = invalid, "no lineup, nothing to filter")

    ' What the PIN pad asks for, over a stand-in digest whose "hash" is its input.
    pins = { values: {} }
    pins.Read = section.Read
    pins.Write = section.Write
    pins.Flush = section.Flush
    pins.Delete = section.Delete
    ask = function(pins as object, registry as object, digest as object, kind as string, pin as string, old = "" as string, cap = "" as string) as object
        return FamilyAnswer(pins, registry, digest, { kind: kind, pin: pin, old: old, cap: cap }, 1000, "s")
    end function
    FamilyCheckThat(ask(pins, registry, digest, "turnOff", "1234").result = "failed", "nothing to check with no PIN")
    FamilyCheckThat(ask(pins, registry, digest, "setFirst", "1234").result = "ok" and FamilyLockRead(pins).on, "a first PIN turns the lock on")
    FamilyCheckThat(ask(pins, registry, digest, "setFirst", "9999").result = "failed", "and is never set over")
    wrong = ask(pins, registry, digest, "turnOff", "0000")
    FamilyCheckThat(wrong.result = "wrong" and wrong.triesLeft = 4 and FamilyLockRead(pins).failures = 1 and FamilyLockRead(pins).on, "a wrong PIN is counted and changes nothing")
    FamilyCheckThat(ask(pins, registry, digest, "setCap", "1234", "", "teens").result = "ok" and FamilyLockRead(pins).cap = "teens" and FamilyLockRead(pins).failures = 0, "the right one changes the cap and clears the count")
    FamilyCheckThat(ask(pins, registry, digest, "turnOff", "1234").result = "ok" and not FamilyLockRead(pins).on, "or turns it off")
    FamilyCheckThat(ask(pins, registry, digest, "changeTo", "5678", "1111").result = "wrong", "a change needs the old PIN")
    FamilyCheckThat(ask(pins, registry, digest, "changeTo", "5678", "1234").result = "ok" and ask(pins, registry, digest, "checkOld", "5678").result = "ok", "and replaces it")
    for i = 1 to 4
        ask(pins, registry, digest, "turnOff", "0000")
    end for
    FamilyCheckThat(ask(pins, registry, digest, "turnOff", "0000").result = "locked", "the fifth wrong PIN in a row locks the pad")
    held = ask(pins, registry, digest, "setCap", "5678", "", "kids")
    FamilyCheckThat(held.result = "locked" and held.waitSeconds = 30 and FamilyLockRead(pins).cap = "teens", "and then even the right one changes nothing")

    order = [{ id: "a", number: 2 }, { id: "b", number: 20 }]
    FamilyCheckThat(FamilyChannelAfter(order, { id: "b", number: 20 }).id = "b", "an allowed channel stays on")
    FamilyCheckThat(FamilyChannelAfter(order, { id: "x", number: 5 }).id = "b", "a hidden one gives way to the next by number")
    FamilyCheckThat(FamilyChannelAfter(order, { id: "x", number: 70 }).id = "a", "and past the last it wraps")

    idle = FamilyRecordDefault()
    FamilyCheckThat(not FamilyIdleLocks(idle, 90000), "with no PIN nothing turns itself on")
    idle.hash = "x"
    FamilyCheckThat(not FamilyIdleLocks(idle, 7199) and FamilyIdleLocks(idle, 7200), "two hours with no key turn it back on")
    idle.on = true
    FamilyCheckThat(not FamilyIdleLocks(idle, 7200), "a lock that is on needs nothing")

    done = { state: "SignedIn", auth: { isAdministrator: true, serverId: "a" } }
    FamilyCheckThat(FamilyResetOutcome(done, "a") = "approved" and FamilyResetOutcome(done, "b") = "unreachable", "only the TV's own server approves")
    done.auth.isAdministrator = false
    FamilyCheckThat(FamilyResetOutcome(done, "a") = "notAdministrator", "and only its administrators")
    FamilyCheckThat(FamilyResetOutcome({ state: "Expired" }, "a") = "expired" and FamilyResetOutcome({ state: "Failed", reason: "QuickConnectDisabled" }, "a") = "disabled" and FamilyResetOutcome({ state: "Failed", reason: "Timeout" }, "a") = "unreachable", "each end has its words")
    gone = FamilyResetRecord({ on: true, cap: "kids", salt: "s", hash: "h", failures: 7, lockedAt: 1, lockedUntil: 2 })
    FamilyCheckThat(not gone.on and gone.hash = "" and gone.failures = 0 and gone.lockedUntil = 0 and gone.cap = "kids", "a reset forgets the PIN and keeps the cap")
    FamilyCheckThat(FamilyResetKey("code", "OK") = "" and FamilyResetKey("code", "back") = "close" and FamilyResetKey("expired", "OK") = "again" and FamilyResetKey("done", "OK") = "close", "OK asks again only after a failure")
    FamilyCheckThat(FamilyResetDeviceId("abc") <> "abc", "the approver never signs in as this TV")

    print "DONE " + str(m.passed + m.failed).trim() + " checks, " + str(m.failed).trim() + " failed"
end sub
