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

    print "DONE " + str(m.passed + m.failed).trim() + " checks, " + str(m.failed).trim() + " failed"
end sub
