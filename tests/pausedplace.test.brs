' Headless tests of source/playback/PausedPlace.bs: the kept paused place's record, its versioned bounded text and its fail-closed validation (Roku item 6, 6e-1; Fire's Kept / Place / returnTo, ADR-0021
' amendment: a paused place is kept 60 minutes after the screen stops). What is parsed here is persisted data, so every way it can be wrong must give "no place", never a partial one. Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function t0() as double
    return 1760000000000#
end function

function minutes(n as double) as double
    return n * 60000#
end function

function blockOf(startMin as double, endMin as double, offsetMin as double) as object
    return { startMs: t0() + minutes(startMin), endMs: t0() + minutes(endMin), itemId: "synthetic-item-0001", mediaStartOffsetMs: minutes(offsetMin) }
end function

function placeOf(block as object, mediaMs as double, savedAtMs as double) as object
    return { channelId: "synthetic-channel-1", block: block, mediaMs: mediaMs, savedAtMs: savedAtMs }
end function

' A well-formed text for the default block (minutes 0 to 60, no offset), paused at minute 10, saved at t0 + 10 minutes.
function goodText() as dynamic
    return PausedPlaceEncode(placeOf(blockOf(0#, 60#, 0#), minutes(10#), t0() + minutes(10#)))
end function

function rejected(text as dynamic, nowMs as double) as boolean
    return PausedPlaceDecode(text, nowMs).ok = false
end function

function reasonOf(text as dynamic, nowMs as double) as string
    return PausedPlaceDecode(text, nowMs).reason
end function

function parts(text as string) as object
    out = []
    rest = text
    while true
        at = Instr(1, rest, "|")
        if at = 0
            out.push(rest)
            exit while
        end if
        out.push(Left(rest, at - 1))
        rest = Mid(rest, at + 1)
    end while
    return out
end function

function joined(fields as object) as string
    out = ""
    for i = 0 to fields.count() - 1
        if i > 0
            out = out + "|"
        end if
        out = out + fields[i]
    end for
    return out
end function

' The good text with field `index` (0 based) replaced.
function withField(index as integer, value as string) as string
    fields = parts(goodText())
    fields[index] = value
    return joined(fields)
end function

' A lineup whose item map holds the test item (present) or nothing (the item has left the library).
function lineupOf(present as boolean) as object
    items = {}
    if present
        items["synthetic-item-0001"] = { title: "Synthetic" }
    end if
    return { items: items }
end function

function channelOfBlock(id as string, block as object) as object
    return { id: id, number: 1, name: "Synthetic", days: [{ startMs: block.startMs, endMs: block.startMs + 86400000#, blocks: [block] }] }
end function

sub Main()
    m.total = 0
    m.failed = 0
    now = t0() + minutes(20#)
    text = goodText()

    ' ---- the record and its text
    check("encode: a place encodes", text <> invalid)
    check("encode: version 1, eight fields", parts(text).count() = 8 and parts(text)[0] = "1")
    check("encode: exact epoch-ms text (seconds, a dot, three digits of ms)", parts(text)[2] = "1760000000.000" and parts(text)[3] = "1760003600.000")
    precise = PausedPlaceEncode(placeOf({ startMs: 1760000000123#, endMs: 1760003600123#, itemId: "synthetic-item-0001", mediaStartOffsetMs: 0# }, 600007#, 1760000600001#))
    check("encode: milliseconds are kept to the digit", parts(precise)[2] = "1760000000.123" and parts(precise)[5] = "600.007" and parts(precise)[6] = "1760000600.001")
    check("encode: the item id is not in the text, a fingerprint is", Instr(1, text, "synthetic-item") = 0 and len(parts(text)[7]) = 16)
    check("encode: the same item gives the same fingerprint", PausedPlaceItemKey("synthetic-item-0001") = parts(text)[7])
    check("encode: another item gives another fingerprint", PausedPlaceItemKey("synthetic-item-0002") <> PausedPlaceItemKey("synthetic-item-0001"))
    check("encode: the text is bounded", len(text) <= PausedPlaceMaxLength())

    decoded = PausedPlaceDecode(text, now)
    check("decode: a good text decodes", decoded.ok)
    check("decode: the fields come back exactly", decoded.value.channelId = "synthetic-channel-1" and decoded.value.startMs = t0() and decoded.value.endMs = t0() + minutes(60#) and decoded.value.offsetMs = 0# and decoded.value.mediaMs = minutes(10#) and decoded.value.savedAtMs = t0() + minutes(10#))
    check("decode: the fingerprint comes back", decoded.value.itemKey = PausedPlaceItemKey("synthetic-item-0001"))
    round = PausedPlaceDecode(precise, 1760001000000#)
    check("decode: epoch-ms precision survives the round trip", round.ok and round.value.startMs = 1760000000123# and round.value.mediaMs = 600007# and round.value.savedAtMs = 1760000600001#)
    check("decode: a reason is a plain word, never the text", PausedPlaceDecode("x", now).reason = "version")

    ' ---- the encoder refuses what it could not read back
    check("encode: a slate has no place", PausedPlaceEncode(placeOf({ startMs: t0(), endMs: t0() + minutes(30#), itemId: invalid, mediaStartOffsetMs: 0# }, 0#, t0())) = invalid)
    check("encode: a channel id with a bar is refused", PausedPlaceEncode({ channelId: "a|b", block: blockOf(0#, 60#, 0#), mediaMs: 0#, savedAtMs: t0() }) = invalid)
    check("encode: an empty channel id is refused", PausedPlaceEncode({ channelId: "", block: blockOf(0#, 60#, 0#), mediaMs: 0#, savedAtMs: t0() }) = invalid)
    check("encode: a negative media position is refused", PausedPlaceEncode(placeOf(blockOf(0#, 60#, 0#), -1#, t0())) = invalid)
    check("encode: a place past the cut is refused", PausedPlaceEncode(placeOf(blockOf(0#, 60#, 0#), minutes(61#), t0())) = invalid)
    check("encode: not an object is refused", PausedPlaceEncode(invalid) = invalid)

    ' ---- fail closed: the input
    check("closed: invalid", rejected(invalid, now))
    check("closed: a number is not text", rejected(7, now))
    check("closed: an empty string", rejected("", now))
    check("closed: over-long input", rejected(text + String(PausedPlaceMaxLength(), "a"), now))
    check("closed: over-long input is judged by length first", reasonOf(String(5000, "1"), now) = "length")
    check("closed: wrong version", rejected(withField(0, "2"), now) and reasonOf(withField(0, "2"), now) = "version")
    check("closed: version 0", rejected(withField(0, "0"), now))
    check("closed: an empty version", rejected(withField(0, ""), now))
    check("closed: too few fields", rejected(joined([parts(text)[0], parts(text)[1], parts(text)[2]]), now) and reasonOf(joined([parts(text)[0]]), now) = "fields")
    check("closed: an extra field", rejected(text + "|extra", now) and reasonOf(text + "|extra", now) = "fields")
    check("closed: a trailing bar (an empty last field)", rejected(text + "|", now))
    check("closed: a duplicated field", rejected(joined([parts(text)[0], parts(text)[1], parts(text)[2], parts(text)[2], parts(text)[3], parts(text)[4], parts(text)[5], parts(text)[6], parts(text)[7]]), now))
    check("closed: a doubled bar (an empty field)", rejected(withField(2, "") , now))

    ' ---- fail closed: the channel
    check("closed: an empty channel", rejected(withField(1, ""), now) and reasonOf(withField(1, ""), now) = "channel")
    check("closed: a channel with a space", rejected(withField(1, "a b"), now))
    check("closed: a channel with a newline", rejected(withField(1, "a" + chr(10) + "b"), now))
    check("closed: a channel with a non-ASCII byte", rejected(withField(1, "a" + chr(233)), now))
    check("closed: a channel over 80 characters", rejected(withField(1, String(81, "a")), now))
    check("closed: a channel of 80 characters is fine", PausedPlaceDecode(withField(1, String(80, "a")), now).ok or len(withField(1, String(80, "a"))) > PausedPlaceMaxLength())

    ' ---- fail closed: the numbers must be exact
    for each bad in ["", "x", "1", "1.5", "1.50", "1.5000", "-1.000", "+1.000", "1e12.000", "1,000", " 1.000", "1.000 ", "1..000", "1.0.000", "0x10.000", "١٢٣.000", "99999999999999999999.000", "4503599627371.000", "01.000", ".000", "1."]
        check("closed: the start " + chr(34) + bad + chr(34) + " is not an exact ms number", rejected(withField(2, bad), now))
    end for
    check("closed: a leading zero is refused (one text per value)", rejected(withField(2, "01760000000.000"), now))
    check("closed: -0 is refused", rejected(withField(5, "-0.000"), now))
    check("closed: a number that overflows 2^52 ms is refused", rejected(withField(6, "4503599627371.000"), now))
    check("closed: NaN is refused", rejected(withField(2, "nan.000"), now) and rejected(withField(2, "inf.000"), now))
    check("closed: a long digit run is refused, not rounded", rejected(withField(2, "12345678901234567890.123"), now))

    ' ---- fail closed: ranges
    check("closed: a block that ends before it starts", rejected(withField(3, "1759999999.000"), now) and reasonOf(withField(3, "1759999999.000"), now) = "range")
    check("closed: a block of no length", rejected(withField(3, parts(text)[2]), now))
    check("closed: a block over 48 hours", rejected(withField(3, "1760180000.000"), now))
    check("closed: a media offset over 48 hours", rejected(withField(4, "172800.001"), now))
    check("closed: a media position before the in-point", rejected(withField(5, "0.000"), now) = false and rejected(joined([parts(text)[0], parts(text)[1], parts(text)[2], parts(text)[3], "600.000", "599.999", parts(text)[6], parts(text)[7]]), now))
    check("closed: a media position past the cut", rejected(withField(5, "3600.001"), now))
    check("closed: a media position at the cut is read (restore drops it)", PausedPlaceDecode(withField(5, "3600.000"), now).ok)
    check("closed: a fingerprint of 15 digits", rejected(withField(7, "0123456789abcde"), now))
    check("closed: a fingerprint of 17 digits", rejected(withField(7, "0123456789abcdef0"), now))
    check("closed: a fingerprint with a non-hex digit", rejected(withField(7, "0123456789abcdeg"), now))
    check("closed: an upper-case fingerprint is refused (one text per value)", rejected(withField(7, "0123456789ABCDEF"), now))

    ' ---- the hold: 60 minutes, on the wall clock (the only clock that survives a relaunch)
    savedAt = t0() + minutes(10#)
    check("hold: the hold is 60 minutes", PausedPlaceHoldMs() = minutes(60#))
    check("hold: just saved is kept", PausedPlaceDecode(text, savedAt).ok)
    check("hold: 60 minutes later is still kept", PausedPlaceDecode(text, savedAt + minutes(60#)).ok)
    check("hold: a millisecond past 60 minutes is expired", rejected(text, savedAt + minutes(60#) + 1#) and reasonOf(text, savedAt + minutes(60#) + 1#) = "expired")
    check("hold: a day later is expired", rejected(text, savedAt + minutes(1440#)))
    check("hold: a clock that went backwards (saved in the future) is refused", rejected(text, savedAt - 1#) and reasonOf(text, savedAt - 1#) = "clock")
    check("hold: a clock far in the past is refused", rejected(text, 0#))
    check("hold: a saved-at beyond 2^52 is refused", rejected(withField(6, "4503599627371.000"), now))

    ' ---- restore: the stored TEXT against the lineup's block now (it decodes the text itself at the same clock, so the hold, the clock and every field are checked again; then Fire's sameAs, then returnTo)
    same = blockOf(0#, 60#, 0#)
    kept = PausedPlaceRestore(text, same, now)
    check("restore: the same block keeps the place", kept <> invalid and kept.mediaMs = minutes(10#) and kept.channelId = "synthetic-channel-1" and kept.block.startMs = same.startMs)
    other = blockOf(0#, 60#, 0#)
    other.itemId = "synthetic-item-0002"
    check("restore: another item at the same time drops the place", PausedPlaceRestore(text, other, now) = invalid)
    check("restore: another end drops the place", PausedPlaceRestore(text, blockOf(0#, 90#, 0#), now) = invalid)
    check("restore: another start drops the place", PausedPlaceRestore(text, blockOf(5#, 60#, 0#), now) = invalid)
    check("restore: another media offset drops the place", PausedPlaceRestore(text, blockOf(0#, 60#, 5#), now) = invalid)
    slate = { startMs: same.startMs, endMs: same.endMs, itemId: invalid, mediaStartOffsetMs: 0# }
    check("restore: a block that is a slate now drops the place", PausedPlaceRestore(text, slate, now) = invalid)
    check("restore: no block drops the place", PausedPlaceRestore(text, invalid, now) = invalid)
    check("restore: no text drops the place", PausedPlaceRestore(invalid, same, now) = invalid and PausedPlaceRestore("", same, now) = invalid)
    ' A place saved BEFORE its block's start (so the clock check passes) with the clock still before the block: only the block-not-started rule drops it.
    early = withField(6, "1759999700.000")
    check("restore: a block that has not started by the clock drops the place (saved before the start, so the clock refusal is not what drops it)", PausedPlaceDecode(early, t0() - minutes(1#)).ok and PausedPlaceRestore(early, same, t0() - minutes(1#)) = invalid)
    ' The hold and the clock are checked at restore time too, whatever ran before.
    savedAtMs = t0() + minutes(10#)
    check("restore: a place older than 60 minutes is dropped", PausedPlaceRestore(text, same, savedAtMs + minutes(60#) + 1#) = invalid)
    check("restore: a place of exactly 60 minutes is kept", PausedPlaceRestore(text, same, savedAtMs + minutes(60#)) <> invalid)
    check("restore: a clock that went backwards drops the place", PausedPlaceRestore(text, same, savedAtMs - 1#) = invalid)
    ' The block's fields are checked as numbers before anything is compared (a wrong type must not raise at a cold launch).
    badStart = { startMs: "0", endMs: same.endMs, itemId: "synthetic-item-0001", mediaStartOffsetMs: 0# }
    check("restore: a text start drops the place", PausedPlaceRestore(text, badStart, now) = invalid)
    badEnd = { startMs: same.startMs, endMs: invalid, itemId: "synthetic-item-0001", mediaStartOffsetMs: 0# }
    check("restore: an invalid end drops the place", PausedPlaceRestore(text, badEnd, now) = invalid)
    noOffset = { startMs: same.startMs, endMs: same.endMs, itemId: "synthetic-item-0001" }
    check("restore: a block with no media offset drops the place", PausedPlaceRestore(text, noOffset, now) = invalid)
    check("restore: an AA that is not a block drops the place", PausedPlaceRestore(text, {}, now) = invalid)
    check("restore: a number for the text drops the place", PausedPlaceRestore(7, same, now) = invalid)
    emptyItem = blockOf(0#, 60#, 0#)
    emptyItem.itemId = ""
    check("restore: an empty item id drops the place", PausedPlaceRestore(text, emptyItem, now) = invalid)
    check("encode: an empty item id is refused", PausedPlaceEncode(placeOf(emptyItem, minutes(10#), t0() + minutes(10#))) = invalid)
    aheadText = PausedPlaceEncode(placeOf(same, minutes(50#), t0() + minutes(10#)))
    ahead = PausedPlaceRestore(aheadText, same, t0() + minutes(20#))
    check("restore: a place ahead of live is clamped to live", ahead <> invalid and ahead.mediaMs = minutes(20#))
    atCutText = withField(5, "3600.000")
    check("restore: a place at the cut is dropped", PausedPlaceRestore(atCutText, same, now) = invalid)
    ended = PausedPlaceRestore(text, same, t0() + minutes(70#))
    check("restore: an ended block's place (70 minutes in, saved at 10) keeps the place (behind, caught up at the item's end)", ended <> invalid and ended.mediaMs = minutes(10#))
    check("restore: an ended block's place older than the hold is dropped", PausedPlaceRestore(text, same, t0() + minutes(71#)) = invalid)
    split = blockOf(0#, 30#, 40#)
    splitText = PausedPlaceEncode(placeOf(split, minutes(45#), t0() + minutes(10#)))
    keptSplit = PausedPlaceRestore(splitText, split, now)
    check("restore: a split item keeps its media place", keptSplit <> invalid and keptSplit.mediaMs = minutes(45#))

    ' ---- the limits are exact: a text at the longest width is read, one character more is not
    widest = "1|" + String(80, "a") + "|4503599000000.000|4503599172800.000|172800.000|345600.000|4503599000000.000|0123456789abcdef"
    check("limit: the widest valid text is the longest read (" + PausedPlaceMaxLength().toStr() + ")", len(widest) = PausedPlaceMaxLength())
    widestNow = 4503599000000000# + minutes(60#)
    check("limit: the widest valid text is read", PausedPlaceDecode(widest, widestNow).ok)
    check("limit: one character more is refused as too long", PausedPlaceDecode(widest + "0", widestNow).reason = "length")
    check("limit: 2^52 ms exactly is parsed and written back", PausedPlaceParseMs("4503599627370.496") = 4503599627370496# and PausedPlaceMsText(4503599627370496#) = "4503599627370.496")
    check("limit: one millisecond more than 2^52 is refused", PausedPlaceParseMs("4503599627370.497") = invalid and PausedPlaceMsText(4503599627370497#) = invalid)
    check("limit: a 48 hour span exactly is read", PausedPlaceDecode(joined([parts(text)[0], parts(text)[1], "1760000000.000", "1760172800.000", "0.000", "600.000", "1760000600.000", parts(text)[7]]), 1760000600000# + 60000#).ok)
    check("limit: a 48 hour span plus a millisecond is refused", PausedPlaceDecode(joined([parts(text)[0], parts(text)[1], "1760000000.000", "1760172800.001", "0.000", "600.000", "1760000600.000", parts(text)[7]]), 1760000600000# + 60000#).reason = "range")
    check("limit: a media offset of 48 hours exactly is read", PausedPlaceDecode(joined([parts(text)[0], parts(text)[1], "1760000000.000", "1760003600.000", "172800.000", "172800.000", "1760000600.000", parts(text)[7]]), 1760000600000# + 60000#).ok)

    ' ---- the number types the clock may be built from, and boxed values (roDouble, roString, as tests/boxed.test.brs)
    check("types: a LongInteger ms is accepted", PausedPlaceMsText(1760000000123&) = "1760000000.123")
    check("types: an Integer ms is accepted", PausedPlaceMsText(5000) = "5.000")
    check("types: a Float ms is accepted only when whole", PausedPlaceMsText(1500!) = "1.500")
    check("types: text is not a number", PausedPlaceMsText("1000") = invalid and PausedPlaceMsText(invalid) = invalid)
    boxedPlace = {
        channelId: box("synthetic-channel-1"),
        block: { startMs: box(t0()), endMs: box(t0() + minutes(60#)), itemId: box("synthetic-item-0001"), mediaStartOffsetMs: box(0#) },
        mediaMs: box(minutes(10#)),
        savedAtMs: box(t0() + minutes(10#))
    }
    boxedText = PausedPlaceEncode(boxedPlace)
    check("boxed: a place of boxed values encodes to the same text", boxedText = text)
    boxedBlock = { startMs: box(t0()), endMs: box(t0() + minutes(60#)), itemId: box("synthetic-item-0001"), mediaStartOffsetMs: box(0#) }
    boxedRestore = PausedPlaceRestore(box(text), boxedBlock, box(now))
    check("boxed: a boxed text and block restore the same place", boxedRestore <> invalid and boxedRestore.mediaMs = minutes(10#))

    ' ---- the save rate (6e-3): at most one save per interval, a trailing save for what came in between
    check("rate: the interval is two seconds", PausedPlaceMinSaveMs() = 2000#)
    check("rate: nothing saved yet saves now", PausedPlaceSaveDelayMs(invalid, 5000#) = 0#)
    check("rate: just saved waits the whole interval", PausedPlaceSaveDelayMs(5000#, 5000#) = 2000#)
    check("rate: 500 ms after a save waits 1500 ms", PausedPlaceSaveDelayMs(5000#, 5500#) = 1500#)
    check("rate: exactly the interval after a save saves now", PausedPlaceSaveDelayMs(5000#, 7000#) = 0#)
    check("rate: long after a save saves now", PausedPlaceSaveDelayMs(5000#, 99000#) = 0#)
    check("rate: a clock that went backwards waits the whole interval (never a burst)", PausedPlaceSaveDelayMs(5000#, 4000#) = 2000#)
    check("rate: a last save that is not a number saves now", PausedPlaceSaveDelayMs("x", 5000#) = 0#)
    last = invalid
    saves = 0
    for at = 0 to 1900 step 100
        if PausedPlaceSaveDelayMs(last, 0# + at) = 0#
            saves = saves + 1
            last = 0# + at
        end if
    end for
    check("rate: twenty settled steps 100 ms apart make one save in two seconds", saves = 1)
    last = invalid
    saves = 0
    for at = 0 to 9900 step 100
        if PausedPlaceSaveDelayMs(last, 0# + at) = 0#
            saves = saves + 1
            last = 0# + at
        end if
    end for
    check("rate: a hundred steps over ten seconds make at most five saves", saves <= 5 and saves >= 4)

    ' ---- the media position that is saved: the transport's settled target, a whole millisecond, inside the block
    mediaBlock = blockOf(0#, 60#, 5#)
    check("media: a whole millisecond inside the block is kept", PausedPlaceMedia(minutes(20#), mediaBlock) = minutes(20#))
    check("media: a fraction is floored (the player's position is fractional)", PausedPlaceMedia(minutes(20#) + 0.9, mediaBlock) = minutes(20#))
    check("media: before the in-point is the in-point", PausedPlaceMedia(minutes(1#), mediaBlock) = minutes(5#))
    check("media: past the cut is the cut", PausedPlaceMedia(minutes(90#), mediaBlock) = minutes(65#))
    check("media: a number type that is not a Double is read", PausedPlaceMedia(1200000, mediaBlock) = 1200000#)
    check("media: not a number is the in-point", PausedPlaceMedia(invalid, mediaBlock) = minutes(5#) and PausedPlaceMedia("x", mediaBlock) = minutes(5#))

    ' ---- exact numbers (a Double through CInt is a 24 bit Float on a device: the text is built from pieces below 10000)
    for each pair in [[0#, "0"], [7#, "7"], [9999#, "9999"], [10000#, "10000"], [12345678#, "12345678"], [99999999#, "99999999"], [100000000#, "100000000"], [123456789012#, "123456789012"], [1760000000123#, "1760000000123"], [4503599627370496#, "4503599627370496"]]
        check("whole text: " + pair[1], PausedPlaceWholeText(pair[0]) = pair[1])
    end for
    check("whole text: a pause at 99,999,999 ms of media is exact", PausedPlaceMsText(99999999#) = "99999.999" and PausedPlaceMsText(16777217#) = "16777.217" and PausedPlaceMsText(33554433#) = "33554.433")

    check("media: a fractional in-point and cut are floored too", PausedPlaceMedia(minutes(20#), { startMs: t0(), endMs: t0() + 3600000.7, itemId: "x", mediaStartOffsetMs: 1000.5 }) = minutes(20#) and PausedPlaceMedia(0#, { startMs: t0(), endMs: t0() + 3600000.7, itemId: "x", mediaStartOffsetMs: 1000.5 }) = 1000# and PausedPlaceMedia(minutes(90#), { startMs: t0(), endMs: t0() + 3600000.7, itemId: "x", mediaStartOffsetMs: 1000.5 }) = 3601001#)
    check("whole text: a negative reads as 0 and cannot loop for ever", PausedPlaceWholeText(-5#) = "0")

    ' ---- when stopping the stream clears the kept place
    check("stop: a place this process holds is cleared with the stream", PausedPlaceStopClears(true, false))
    check("stop: no place of this process (a cold launch's library load stops the stream first) clears nothing", not PausedPlaceStopClears(false, false))
    check("stop: leaving the app keeps the place", not PausedPlaceStopClears(true, true) and not PausedPlaceStopClears(false, true))

    ' ---- the lineup's block for a stored start
    chan = channelOfBlock("synthetic-channel-1", blockOf(0#, 60#, 0#))
    check("blockAt: the block that starts at the stored start", PausedPlaceBlockAt(chan, t0()).itemId = "synthetic-item-0001")
    check("blockAt: no block starts there", PausedPlaceBlockAt(chan, t0() + 1#) = invalid)
    slateChan = { id: "c", days: [{ startMs: t0(), endMs: t0() + minutes(1440#), blocks: [{ startMs: t0(), endMs: t0() + minutes(30#), itemId: invalid, mediaStartOffsetMs: 0# }] }] }
    check("blockAt: a slate is not a block to resume", PausedPlaceBlockAt(slateChan, t0()) = invalid)
    check("blockAt: not a channel", PausedPlaceBlockAt(invalid, t0()) = invalid and PausedPlaceBlockAt({}, t0()) = invalid and PausedPlaceBlockAt({ days: "x" }, t0()) = invalid)
    check("blockAt: a day with no blocks", PausedPlaceBlockAt({ days: [{ startMs: t0(), endMs: t0() + 1000#, blocks: invalid }] }, t0()) = invalid)

    ' ---- the launch plan: what the scene does with the slot's text at a cold start
    now = t0() + minutes(20#)
    order = [channelOfBlock("synthetic-channel-0", blockOf(0#, 60#, 0#)), chan]
    plan = PausedPlaceLaunch(text, false, order, now, lineupOf(true))
    check("launch: a good place in the lineup restores on its channel", plan.action = "restore" and plan.channel.id = "synthetic-channel-1" and plan.place.mediaMs = minutes(10#) and plan.place.block.startMs = t0())
    check("launch: nothing loaded and an empty slot does nothing", PausedPlaceLaunch(invalid, true, order, now).action = "none")
    check("launch: nothing loaded from a slot that is not empty clears it", PausedPlaceLaunch(invalid, false, order, now).action = "clear")
    check("launch: a channel that is no longer in the lineup clears", PausedPlaceLaunch(text, false, [channelOfBlock("synthetic-channel-0", blockOf(0#, 60#, 0#))], now).action = "clear")
    check("launch: a block that is no longer at that start clears", PausedPlaceLaunch(text, false, [channelOfBlock("synthetic-channel-1", blockOf(5#, 60#, 0#))], now).action = "clear")
    otherItem = blockOf(0#, 60#, 0#)
    otherItem.itemId = "synthetic-item-0002"
    check("launch: another item at that time clears", PausedPlaceLaunch(text, false, [channelOfBlock("synthetic-channel-1", otherItem)], now).action = "clear")
    check("launch: a block that has not started by the clock clears (saved before the start, so the clock refusal is not what clears it)", PausedPlaceDecode(early, t0() - minutes(1#)).ok and PausedPlaceLaunch(early, false, order, t0() - minutes(1#)).action = "clear")
    check("launch: an item that has left the library clears (the same gate every other start has)", PausedPlaceLaunch(text, false, order, now, lineupOf(false)).action = "clear")
    check("launch: an item the lineup still has restores", PausedPlaceLaunch(text, false, order, now, lineupOf(true)).action = "restore")
    check("launch: a lineup with no item map is unknown, so the place restores as before", PausedPlaceLaunch(text, false, order, now, {}).action = "restore" and PausedPlaceLaunch(text, false, order, now, invalid).action = "restore")
    check("launch: a place at the cut clears", PausedPlaceLaunch(withField(5, "3600.000"), false, order, now).action = "clear")
    check("launch: a place older than the hold clears", PausedPlaceLaunch(text, false, order, t0() + minutes(10#) + minutes(61#)).action = "clear")
    check("launch: a lineup that is not a list clears", PausedPlaceLaunch(text, false, invalid, now).action = "clear" and PausedPlaceLaunch(text, false, "x", now).action = "clear")
    check("launch: a clock that is not a number cannot decide (clear when the slot is not empty, none when it is)", PausedPlaceLaunch(text, false, order, invalid).action = "clear" and PausedPlaceLaunch(invalid, true, order, "now").action = "none")
    check("launch: a channel entry that is not a channel is skipped", PausedPlaceLaunch(text, false, [7, "x", invalid, chan], now).action = "restore")
    check("launch: an ended block keeps the place inside the hold", PausedPlaceLaunch(text, false, order, t0() + minutes(70#)).action = "restore")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
