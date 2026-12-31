' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' The channel a sitting starts on (app/FirstChannel.bs). Only synthetic ids.

sub check(name as string, ok as boolean)
    m.ran = m.ran + 1
    if ok
        print "PASS " + name
    else
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function channelOf(number as integer, ceiling as dynamic) as object
    return { number: number, identity: { ceiling: ceiling } }
end function

sub main()
    m.ran = 0
    m.failed = 0
    order = [channelOf(1, "TV-Y"), channelOf(2, "G"), channelOf(40, "PG"), channelOf(41, "TV-PG"), channelOf(80, "R")]
    check("first: the lowest PG channel, not the little kids' ones", FirstChannel(order).number = 40)
    check("first: with no PG channel, the lowest below PG", FirstChannel([channelOf(1, "R"), channelOf(2, "G"), channelOf(3, "TV-Y")]).number = 2)
    check("first: else the lowest, with or without a ceiling or an identity", FirstChannel([{ number: 5 }, channelOf(6, invalid), channelOf(7, "R")]).number = 5)
    check("first: none of an empty lineup", FirstChannel([]) = invalid)
    print "DONE " + m.ran.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
