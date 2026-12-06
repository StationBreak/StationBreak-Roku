' Headless tests of source/app/LastChannel.bs: the last channel (Roku item 6, 6f-1; Fire: Menu and the remote's Last Channel key return to the channel before this one, OverlayKeys.kt 55-56, LiveCommand.Previous).
' Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function chan(id as string, number as integer) as object
    return { id: id, number: number, name: "Synthetic " + number.toStr() }
end function

sub Main()
    m.total = 0
    m.failed = 0
    order = [chan("synthetic-a", 1), chan("synthetic-b", 2), chan("synthetic-c", 3)]

    state = LastChannelNew()
    check("new: nothing is current or previous", state.current = invalid and state.previous = invalid)
    check("new: no last channel to go to", LastChannelTarget(state, order) = invalid)

    state = LastChannelTuned(state, "synthetic-a")
    check("first tune: current only, still no last channel", state.current = "synthetic-a" and state.previous = invalid and LastChannelTarget(state, order) = invalid)
    state = LastChannelTuned(state, "synthetic-b")
    check("second channel: the first is the last channel", state.current = "synthetic-b" and state.previous = "synthetic-a" and LastChannelTarget(state, order).id = "synthetic-a")
    state = LastChannelTuned(state, "synthetic-b")
    check("a settle on the same channel changes nothing (a rebuild, a re-tune)", state.current = "synthetic-b" and state.previous = "synthetic-a")
    state = LastChannelTuned(state, "synthetic-a")
    check("going to the last channel swaps: the channel left becomes the last", state.current = "synthetic-a" and state.previous = "synthetic-b" and LastChannelTarget(state, order).id = "synthetic-b")
    state = LastChannelTuned(state, "synthetic-c")
    check("flipping on moves the last channel to the one left", state.current = "synthetic-c" and state.previous = "synthetic-a")

    gone = LastChannelTarget(state, [chan("synthetic-b", 2), chan("synthetic-c", 3)])
    check("a last channel that was switched off is no target", gone = invalid)
    check("a lineup that is not a list is no target", LastChannelTarget(state, invalid) = invalid and LastChannelTarget(state, "x") = invalid)
    check("entries that are not channels are skipped", LastChannelTarget(state, [7, "x", invalid, chan("synthetic-a", 1)]).id = "synthetic-a")
    same = { current: "synthetic-a", previous: "synthetic-a" }
    check("a last channel equal to the current one is no target", LastChannelTarget(same, order) = invalid)
    check("a state that is not a state is no target", LastChannelTarget(invalid, order) = invalid and LastChannelTarget({}, order) = invalid)

    check("tuned: an id that is not text changes nothing", LastChannelTuned(state, invalid).current = "synthetic-c" and LastChannelTuned(state, 7).current = "synthetic-c" and LastChannelTuned(state, "").current = "synthetic-c")
    check("tuned: a state that is not a state starts afresh", LastChannelTuned(invalid, "synthetic-a").current = "synthetic-a")
    check("tuned: the state is returned, the argument is not changed", LastChannelTuned(state, "synthetic-b").previous = "synthetic-c" and state.previous = "synthetic-a")

    ' Left goes to the last channel only while LIVE: behind or paused, Left is the step back (Fire: Left and Right scrub while paused).
    check("key: Left while live is the last channel", LastChannelKeyIs("left", false))
    check("key: Left while behind or paused is not", not LastChannelKeyIs("left", true))
    check("key: no other key is", not LastChannelKeyIs("right", false) and not LastChannelKeyIs("up", false) and not LastChannelKeyIs("OK", false) and not LastChannelKeyIs("", false))

    ' Fire's Menu is a COMMIT, not a pending flip (Flipping.kt `recall`/`previous`: it cancels a settle in flight and lands on `tuned.previous` now, and a second Menu waits for the first, so it sees the channel the first went to).
    ' The scene does the same: Left tunes at once and records the channel (emitTuned), so each press is relative to the channel the last one landed on. A flip's number still moving (Down, not yet settled) is never recorded.
    state = LastChannelNew()
    state = LastChannelTuned(state, "synthetic-a")
    state = LastChannelTuned(state, "synthetic-b")
    first = LastChannelTarget(state, order)
    check("sequence: the first Left goes to the channel before this one", first.id = "synthetic-a")
    state = LastChannelTuned(state, first.id)
    second = LastChannelTarget(state, order)
    check("sequence: a second Left at once goes back (it swaps)", second.id = "synthetic-b")
    state = LastChannelTuned(state, second.id)
    check("sequence: a third Left goes to the first again", LastChannelTarget(state, order).id = "synthetic-a")
    state = LastChannelNew()
    state = LastChannelTuned(state, "synthetic-a")
    state = LastChannelTuned(state, "synthetic-b")
    pendingDown = state
    check("sequence: Down then Left before the settle goes to the channel before the PLAYING one (Fire: tuned.previous)", LastChannelTarget(pendingDown, order).id = "synthetic-a" and pendingDown.current = "synthetic-b")
    ' The target is the order's own entry (the scene tunes it as it is), and the first of two entries with one id.
    entryOrder = [chan("synthetic-a", 1), chan("synthetic-b", 2)]
    state = LastChannelTuned(LastChannelTuned(LastChannelNew(), "synthetic-a"), "synthetic-b")
    ownTarget = LastChannelTarget(state, entryOrder)
    ownTarget.touched = true
    check("target: it is the order's own entry, not a copy (a change through it is seen in the order)", entryOrder[0].touched = true)
    dup = [chan("synthetic-a", 1), chan("synthetic-b", 2), chan("synthetic-a", 9)]
    check("target: two entries with one id give the first", LastChannelTarget(state, dup).number = 1)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
