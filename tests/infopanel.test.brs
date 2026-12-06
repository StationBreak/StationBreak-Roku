' Headless tests of source/ui/InfoPanel.bs: the program info on the live screen (Roku item 6, 6f-2b part 1; Fire: Info shows the program's info, OverlayKeys.kt, the overview scrolls with Up and Down, Back dismisses). Real-sized
' timestamps, synthetic ids and titles only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function minutes(n as integer) as double
    return (0# + n) * 60000#
end function

function hid(n as integer) as string
    return Right(String(32, "0") + n.toStr(), 32)
end function

function channelOf(id as string, number as integer, base as double, triples as object) as object
    blocks = []
    for each triple in triples
        itemId = invalid
        if triple[2] <> invalid
            itemId = hid(triple[2])
        end if
        blocks.push({ startMs: base + minutes(triple[0]), endMs: base + minutes(triple[1]), itemId: itemId, mediaStartOffsetMs: 0# })
    end for
    return { id: id, number: number, name: "Synthetic " + id, hidden: invalid, days: [{ n: 1#, startMs: base, endMs: base + 86400000#, blocks: blocks }] }
end function

function itemsOf() as object
    items = {}
    items[hid(1)] = { title: "Synthetic Movie", kind: "movie", seriesName: invalid, season: invalid, episode: invalid, runtimeMs: 0#, overview: "A synthetic movie overview." }
    items[hid(2)] = { title: "Synthetic Episode Title", kind: "episode", seriesName: "Synthetic Show", season: 2, episode: 5, runtimeMs: 0#, overview: "" }
    return items
end function

sub main()
    m.total = 0
    m.failed = 0
    base = 1762578000000#
    now = base + minutes(22 * 60 + 17)
    channelA = channelOf("a", 1, base, [[0, 1230, 1], [1230, 1380, 2], [1380, 1395, invalid], [1395, 1440, 1]])
    channelB = channelOf("b", 2, base, [[0, 1440, 1]])
    lineup = { nowMs: now, channels: [channelA, channelB], items: itemsOf() }
    model = GuideBuildModel(lineup, now, GuideWindowSpanMs())

    ' ---- what the panel shows: the guide panel's own details for the programme playing on the channel now
    info = InfoPanelFor(model, "a", now, -300)
    check("info: a playing channel has info", info.ok)
    check("info: the title is the show's (the guide's own words)", info.details.title = "Synthetic Show")
    check("info: the episode line", info.details.subtitle = "S2 E5 " + Chr(183) + " Synthetic Episode Title")
    check("info: the channel line says it is playing", info.details.channelLine = "1 " + Chr(183) + " Synthetic a " + Chr(183) + " Playing")
    check("info: a programme on now has its times and progress", info.details.onNow and info.details.timeStart <> "" and info.details.timeEnd <> "" and info.details.timeLeft <> "" and info.details.progress > 0# and info.details.progress < 1#)
    movie = InfoPanelFor(model, "b", now, -300)
    check("info: a movie shows its overview", movie.ok and movie.details.overview = "A synthetic movie overview.")
    check("info: no overview is an empty overview", info.details.overview = "")

    ' ---- when there is nothing to show
    check("info: an unknown channel has none", not InfoPanelFor(model, "nope", now, -300).ok)
    check("info: no channel id has none", not InfoPanelFor(model, invalid, now, -300).ok and not InfoPanelFor(model, 7, now, -300).ok)
    check("info: no model has none", not InfoPanelFor(invalid, "a", now, -300).ok and not InfoPanelFor({}, "a", now, -300).ok)
    slate = InfoPanelFor(model, "a", base + minutes(1380 + 5), -300)
    check("info: a slate on air still gives the guide's slate panel", slate.ok and slate.details.title <> "")

    ' ---- the key that opens it: Right while live (Left is the last channel; paused or behind Right is the scrub)
    check("open: Right while live opens it", InfoPanelOpensOn("right", false))
    check("open: not while behind or paused (Right is the scrub there)", not InfoPanelOpensOn("right", true))
    check("open: no other key opens it", not InfoPanelOpensOn("left", false) and not InfoPanelOpensOn("up", false) and not InfoPanelOpensOn("OK", false) and not InfoPanelOpensOn("", false))

    ' ---- keys while it is up: modal. Back, OK and Right close it; Up and Down scroll a long overview; every other key is taken and does nothing
    check("keys: Back closes", InfoPanelKey("back", false) = "close" and InfoPanelKey("back", true) = "close")
    check("keys: OK closes", InfoPanelKey("OK", true) = "close")
    check("keys: Right closes (it opens it, so it toggles)", InfoPanelKey("right", true) = "close")
    check("keys: Options closes", InfoPanelKey("options", false) = "close")
    check("keys: Up and Down scroll only when the overview overflows", InfoPanelKey("up", true) = "scrollUp" and InfoPanelKey("down", true) = "scrollDown" and InfoPanelKey("up", false) = "none" and InfoPanelKey("down", false) = "none")
    check("keys: Left, the media keys and the rest are taken and do nothing", InfoPanelKey("left", true) = "none" and InfoPanelKey("play", true) = "none" and InfoPanelKey("rewind", false) = "none" and InfoPanelKey("replay", false) = "none" and InfoPanelKey("", false) = "none")

    ' ---- the scroll: whole lines, kept inside the text
    check("scroll: down moves a line", InfoPanelScroll(0, 10, 4, "scrollDown") = 1)
    check("scroll: up moves a line back", InfoPanelScroll(3, 10, 4, "scrollUp") = 2)
    check("scroll: never above the first line", InfoPanelScroll(0, 10, 4, "scrollUp") = 0)
    check("scroll: never past the last full view (total minus visible)", InfoPanelScroll(6, 10, 4, "scrollDown") = 6 and InfoPanelScroll(5, 10, 4, "scrollDown") = 6)
    check("scroll: text that fits does not scroll", InfoPanelScroll(0, 3, 4, "scrollDown") = 0 and InfoPanelScroll(0, 4, 4, "scrollDown") = 0)
    check("scroll: an offset out of range is put back in range", InfoPanelScroll(99, 10, 4, "scrollUp") = 5 and InfoPanelScroll(-5, 10, 4, "scrollDown") = 1)
    check("scroll: another action leaves the offset (clamped)", InfoPanelScroll(2, 10, 4, "none") = 2 and InfoPanelScroll(2, 10, 4, "close") = 2)
    check("scroll: nonsense sizes keep it at 0", InfoPanelScroll(2, -1, 4, "scrollDown") = 0 and InfoPanelScroll(2, 10, 0, "scrollDown") = 0)
    check("scroll: overflow means there is more text than fits", InfoPanelOverflows(10, 4) and not InfoPanelOverflows(4, 4) and not InfoPanelOverflows(3, 4) and not InfoPanelOverflows(0, 0))

    ' ---- Right while paused or behind is NOT the info key: a transport counts as behind when its mode is behind OR it is paused (a fresh pause at the live edge too)
    check("behind: a live transport is not behind", not InfoPanelBehind({ mode: "live", paused: false }))
    check("behind: a behind transport is", InfoPanelBehind({ mode: "behind", paused: false }))
    check("behind: a paused transport is, whatever its mode says", InfoPanelBehind({ mode: "live", paused: true }) and InfoPanelBehind({ mode: "behind", paused: true }))
    check("behind: no transport is live", not InfoPanelBehind(invalid) and not InfoPanelBehind({}) and not InfoPanelBehind("x"))
    check("behind: with that, Right opens the info only for a live transport", InfoPanelOpensOn("right", InfoPanelBehind({ mode: "live", paused: false })) and not InfoPanelOpensOn("right", InfoPanelBehind({ mode: "live", paused: true })))

    ' ---- the lines of the overview: whole lines from the measured heights
    check("lines: a text a bit taller than three lines is four", InfoPanelTotalLines(100, 30) = 4)
    check("lines: an exact multiple is not rounded up", InfoPanelTotalLines(90, 30) = 3)
    check("lines: no text is no lines", InfoPanelTotalLines(0, 30) = 0)
    check("lines: a line height that makes no sense is no lines", InfoPanelTotalLines(100, 0) = 0 and InfoPanelTotalLines(100, -3) = 0 and InfoPanelTotalLines(-5, 30) = 0)
    check("view: the whole lines that fit", InfoPanelVisibleLines(440, 30) = 14 and InfoPanelVisibleLines(30, 30) = 1 and InfoPanelVisibleLines(29, 30) = 0)
    check("view: nonsense is none", InfoPanelVisibleLines(440, 0) = 0 and InfoPanelVisibleLines(-1, 30) = 0)
    check("place: the text moves up by whole lines", InfoPanelLabelY(520, 0, 30) = 520 and InfoPanelLabelY(520, 3, 30) = 430)

    ' ---- the route of a key: the scene asks it once, before the transport keys (the real transport here, so Right while paused is shown to be the scrub and not the info)
    block = { startMs: 0#, endMs: 1800000#, itemId: hid(1), mediaStartOffsetMs: 0# }
    live = LiveTransportNew(block)
    paused = LiveTransportNew(block)
    paused.paused = true
    behind = LiveTransportNew(block)
    behind.mode = "behind"
    check("route: Right while live with a stream opens", InfoPanelKeyRoute(false, false, false, true, live, "right") = "show")
    check("route: Right while paused does NOT open and is the scrub step ahead", InfoPanelKeyRoute(false, false, false, true, paused, "right") = "pass" and LiveTransportKeyRoute(paused, "right").kind = "step" and LiveTransportKeyRoute(paused, "right").direction = "ahead")
    check("route: Right while behind does not open", InfoPanelKeyRoute(false, false, false, true, behind, "right") = "pass")
    check("route: Left while paused is the scrub back, not the info's", InfoPanelKeyRoute(false, false, false, true, paused, "left") = "pass" and LiveTransportKeyRoute(paused, "left").direction = "back")
    check("route: no stream or no transport opens nothing", InfoPanelKeyRoute(false, false, false, false, live, "right") = "pass" and InfoPanelKeyRoute(false, false, false, true, invalid, "right") = "pass")
    check("route: the guide and the Channels screen own their keys", InfoPanelKeyRoute(false, true, false, true, live, "right") = "pass" and InfoPanelKeyRoute(false, false, true, true, live, "right") = "pass" and InfoPanelKeyRoute(true, true, false, true, live, "back") = "pass")
    check("route: other keys while live are not the info's", InfoPanelKeyRoute(false, false, false, true, live, "left") = "pass" and InfoPanelKeyRoute(false, false, false, true, live, "up") = "pass" and InfoPanelKeyRoute(false, false, false, true, live, "OK") = "pass")
    check("route: while the panel is up every key is the panel's, whatever the transport", InfoPanelKeyRoute(true, false, false, true, live, "back") = "modal" and InfoPanelKeyRoute(true, false, false, true, paused, "play") = "modal" and InfoPanelKeyRoute(true, false, false, false, invalid, "left") = "modal")

    ' ---- the clip over the overview is whole lines; the retry of a measure
    check("clip: whole lines only", InfoPanelClipHeight(540, 40) = 520 and InfoPanelClipHeight(540, 36) = 540 and InfoPanelClipHeight(540, 35) = 525)
    check("clip: no line height yet keeps the full view", InfoPanelClipHeight(540, 0) = 540 and InfoPanelClipHeight(540, -1) = 540)
    check("clip: the view is the one set of numbers", InfoPanelViewWidth() = 1664 and InfoPanelViewHeight() = 540)
    check("measure: text with no height yet is measured again, up to the tries", InfoPanelMeasureAgain(200, 0, 30, 0, 5) and InfoPanelMeasureAgain(200, 0, 30, 4, 5) and not InfoPanelMeasureAgain(200, 0, 30, 5, 5))
    check("measure: a probe with no height is measured again too", InfoPanelMeasureAgain(200, 90, 0, 0, 5) and not InfoPanelMeasureAgain(200, 90, 0, 5, 5))
    check("measure: heights on both, or no text, is not measured again", not InfoPanelMeasureAgain(200, 90, 30, 0, 5) and not InfoPanelMeasureAgain(0, 0, 0, 0, 5))

    ' ---- a held Right repeats its press: the press that opened the panel is not closed by its own repeat
    check("held: while Right is held a Right press is swallowed", InfoPanelSwallowsKey("right", true))
    check("held: a Right press after the release closes (not swallowed)", not InfoPanelSwallowsKey("right", false))
    check("held: other keys are never swallowed by it", not InfoPanelSwallowsKey("back", true) and not InfoPanelSwallowsKey("OK", true) and not InfoPanelSwallowsKey("up", true))
    check("held: the release of Right clears it", not InfoPanelHeldAfter(true, "right", false))
    check("held: repeats of the Right press keep it", InfoPanelHeldAfter(true, "right", true))
    check("held: any other key pressed clears it (a lost release cannot leave Right dead)", not InfoPanelHeldAfter(true, "back", true) and not InfoPanelHeldAfter(true, "up", true))
    check("held: another key's release leaves it", InfoPanelHeldAfter(true, "back", false))
    ' the whole hold, as the scene runs it: open, repeats, release, then a press closes
    held = true
    swallowed = 0
    for repeat = 1 to 3
        held = InfoPanelHeldAfter(held, "right", true)
        if InfoPanelSwallowsKey("right", held)
            swallowed = swallowed + 1
        end if
    end for
    held = InfoPanelHeldAfter(held, "right", false)
    check("held: a hold of three repeats is swallowed whole, and the next press after the release closes", swallowed = 3 and not InfoPanelSwallowsKey("right", held) and InfoPanelKey("right", false) = "close")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
