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

    ' ---- restore: the stored place against the lineup's block now (Fire's sameAs, then returnTo)
    stored = PausedPlaceDecode(text, now).value
    same = blockOf(0#, 60#, 0#)
    kept = PausedPlaceRestore(stored, same, now)
    check("restore: the same block keeps the place", kept <> invalid and kept.mediaMs = minutes(10#) and kept.channelId = "synthetic-channel-1" and kept.block.startMs = same.startMs)
    other = blockOf(0#, 60#, 0#)
    other.itemId = "synthetic-item-0002"
    check("restore: another item at the same time drops the place", PausedPlaceRestore(stored, other, now) = invalid)
    check("restore: another end drops the place", PausedPlaceRestore(stored, blockOf(0#, 90#, 0#), now) = invalid)
    check("restore: another start drops the place", PausedPlaceRestore(stored, blockOf(5#, 60#, 0#), now) = invalid)
    check("restore: another media offset drops the place", PausedPlaceRestore(stored, blockOf(0#, 60#, 5#), now) = invalid)
    slate = { startMs: same.startMs, endMs: same.endMs, itemId: invalid, mediaStartOffsetMs: 0# }
    check("restore: a block that is a slate now drops the place", PausedPlaceRestore(stored, slate, now) = invalid)
    check("restore: not an object drops the place", PausedPlaceRestore(stored, invalid, now) = invalid and PausedPlaceRestore(invalid, same, now) = invalid)
    check("restore: a block that has not started by the clock drops the place", PausedPlaceRestore(stored, same, t0() - 1#) = invalid)
    aheadStored = PausedPlaceDecode(PausedPlaceEncode(placeOf(same, minutes(50#), t0() + minutes(10#))), now).value
    ahead = PausedPlaceRestore(aheadStored, same, t0() + minutes(20#))
    check("restore: a place ahead of live is clamped to live", ahead <> invalid and ahead.mediaMs = minutes(20#))
    atCut = PausedPlaceDecode(withField(5, "3600.000"), now).value
    check("restore: a place at the cut is dropped", PausedPlaceRestore(atCut, same, now) = invalid)
    ended = PausedPlaceRestore(stored, same, t0() + minutes(70#))
    check("restore: an ended block keeps the place (behind, caught up at the item's end)", ended <> invalid and ended.mediaMs = minutes(10#))
    split = blockOf(0#, 30#, 40#)
    splitStored = PausedPlaceDecode(PausedPlaceEncode(placeOf(split, minutes(45#), t0() + minutes(10#))), now).value
    keptSplit = PausedPlaceRestore(splitStored, split, now)
    check("restore: a split item keeps its media place", keptSplit <> invalid and keptSplit.mediaMs = minutes(45#))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
