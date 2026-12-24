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
    check("info: the channel line is Fire's: two digits, a dot, the name", info.details.channelLine = "01 " + Chr(183) + " Synthetic a")
    check("info: the slot alone, on now too", info.details.timeLine = "8:30 " + Chr(8211) + " 11:00 PM")
    ' A programme on now that started before local midnight: no weekday (Fire's ProgramText.slot).
    overnight = InfoPanelFor(model, "a", base + minutes(1300), -120)
    check("info: no weekday across midnight", overnight.details.timeLine = "11:30 PM " + Chr(8211) + " 2:00 AM")
    movie = InfoPanelFor(model, "b", now, -300)
    check("info: a movie shows its overview", movie.ok and movie.details.overview = "A synthetic movie overview.")
    check("info: no overview is an empty overview", info.details.overview = "")

    ' ---- when there is nothing to show
    check("info: an unknown channel has none", not InfoPanelFor(model, "nope", now, -300).ok)
    check("info: no channel id has none", not InfoPanelFor(model, invalid, now, -300).ok and not InfoPanelFor(model, 7, now, -300).ok)
    check("info: no model has none", not InfoPanelFor(invalid, "a", now, -300).ok and not InfoPanelFor({}, "a", now, -300).ok)
    slate = InfoPanelFor(model, "a", base + minutes(1380 + 5), -300)
    check("info: a slate on air has its channel and slot, and no words of its own", slate.ok and slate.details.channelLine = "01 " + Chr(183) + " Synthetic a" and slate.details.timeLine <> "" and slate.details.title = "" and slate.details.subtitle = "" and slate.details.overview = "")
    ' A station break and a programme that left the library, set on the cells of a fresh model.
    for each kind in ["break", "removed"]
        other = GuideBuildModel(lineup, now, GuideWindowSpanMs())
        for each cell in other.rows[0].cells
            cell.kind = kind
            cell.overview = "Stale words"
        end for
        got = InfoPanelFor(other, "a", now, -300)
        check("info: a " + kind + " has no title, episode line or overview", got.ok and got.details.title = "" and got.details.subtitle = "" and got.details.overview = "")
    end for
    ' The item the card describes is the programme's own (the one whose title it shows); a slate has none, so nothing is asked of the server for it.
    check("info: the details carry the programme's own item id", info.details.itemId = hid(2) and movie.details.itemId = hid(1))
    check("info: a slate has no item id", slate.details.itemId = "")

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
    check("scroll: down moves three lines (Fire's step)", InfoPanelScroll(0, 12, 6, "scrollDown") = 3 and InfoPanelScrollStep() = 3)
    check("scroll: up moves three lines back", InfoPanelScroll(5, 12, 6, "scrollUp") = 2 and InfoPanelScroll(2, 12, 6, "scrollUp") = 0)
    check("scroll: never above the first line", InfoPanelScroll(0, 10, 4, "scrollUp") = 0)
    check("scroll: never past the last full view (total minus visible)", InfoPanelScroll(6, 10, 4, "scrollDown") = 6 and InfoPanelScroll(5, 10, 4, "scrollDown") = 6 and InfoPanelScroll(4, 10, 4, "scrollDown") = 6 and InfoPanelScroll(3, 10, 4, "scrollDown") = 6)
    check("scroll: text that fits does not scroll", InfoPanelScroll(0, 3, 4, "scrollDown") = 0 and InfoPanelScroll(0, 4, 4, "scrollDown") = 0)
    check("scroll: an offset out of range is put back in range", InfoPanelScroll(99, 10, 4, "scrollUp") = 3 and InfoPanelScroll(-5, 10, 4, "scrollDown") = 3)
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
    check("window: at most 6 lines, all of a shorter overview", InfoPanelWindowLines(10) = 6 and InfoPanelWindowLines(6) = 6 and InfoPanelWindowLines(4) = 4 and InfoPanelWindowLines(0) = 0 and InfoPanelWindowLines(-3) = 0 and InfoPanelMaxLines() = 6)
    check("window: the clip is whole lines of the window's size", InfoPanelWindowHeight(10, 36) = 216 and InfoPanelWindowHeight(4, 36) = 144 and InfoPanelWindowHeight(0, 36) = 0)
    check("window: a line height that makes no sense gives no window", InfoPanelWindowHeight(10, 0) = 0 and InfoPanelWindowHeight(10, -4) = 0)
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
    check("card: 65 percent of the safe width, inside Fire's 480 to 600 dp", InfoPanelCardWidth() = 1123 and InfoPanelCardWidth() >= 960 and InfoPanelCardWidth() <= 1200 and InfoPanelViewWidth() = 1123 - 96)
    check("card: a safe width of 0 or a small one is kept to the narrowest, a large one to the widest", InfoPanelCardWidthOf(0) = 960 and InfoPanelCardWidthOf(1000) = 960 and InfoPanelCardWidthOf(1728) = 1123 and InfoPanelCardWidthOf(3000) = 1200 and InfoPanelCardWidthOf(1480) = 962)
    ' The placeholder bars hold the overview's height until the overview has been measured once (no collapse and regrow).
    check("skeleton: loading, no text: shown; not loading, no text: not shown", InfoPanelSkeletonShown(true, "", false) and not InfoPanelSkeletonShown(false, "", false) and not InfoPanelSkeletonShown(false, "", true))
    check("skeleton: text not yet measured: shown whether or not loading; measured: not shown", InfoPanelSkeletonShown(false, "x", false) and InfoPanelSkeletonShown(true, "x", false) and not InfoPanelSkeletonShown(false, "x", true) and not InfoPanelSkeletonShown(true, "x", true))
    ' What the scene does with an answer.
    answerA = { itemId: "aaa", kind: "details", details: { overview: "Text", year: 1999, genres: ["Drama"], runtimeMinutes: 90, extra: "x" } }
    done = InfoPanelDetailsOutcome(true, "aaa", answerA, {})
    check("answer: the details for the asked item are shown and cached by that id", done.apply and done.more.overview = "Text" and done.more.loading = false and done.more.extra = invalid and done.cache["aaa"].overview = "Text")
    check("answer: a closed panel, another item, no id or not an answer applies nothing", not InfoPanelDetailsOutcome(false, "aaa", answerA, {}).apply and not InfoPanelDetailsOutcome(true, "bbb", answerA, {}).apply and not InfoPanelDetailsOutcome(true, invalid, answerA, {}).apply and not InfoPanelDetailsOutcome(true, "aaa", "x", {}).apply and not InfoPanelDetailsOutcome(true, "aaa", invalid, {}).apply)
    failedAnswer = InfoPanelDetailsOutcome(true, "aaa", { itemId: "aaa", kind: "failed" }, { old: { overview: "o" } })
    check("answer: any other answer leaves the card without details and caches nothing", failedAnswer.apply and failedAnswer.more.loading = false and failedAnswer.more.overview = invalid and failedAnswer.cache.count() = 1 and failedAnswer.cache.doesExist("aaa") = false)
    ' A timed-out details call (ItemDetailsReduce: kind "failed", reason "Failed") is that same answer: the bars go (no longer loading, no text), the card keeps the schedule's own lines (nothing of the details is set), and nothing is cached, so opening the panel again asks again.
    timedOut = InfoPanelDetailsOutcome(true, "aaa", { itemId: "aaa", kind: "failed", reason: "Failed", details: invalid }, {})
    check("answer: a timed-out call drops the bars, keeps the schedule's lines and is not cached", timedOut.apply and not InfoPanelSkeletonShown(timedOut.more.loading, "", false) and timedOut.more.overview = invalid and timedOut.cache.count() = 0)
    fullCache = {}
    for n = 1 to 16
        fullCache["k" + StrI(n).trim()] = { loading: false }
    end for
    check("answer: the cache holds 16 items, then starts over with the new one", InfoPanelDetailsOutcome(true, "aaa", answerA, fullCache).cache.count() = 1 and InfoPanelDetailsOutcome(true, "aaa", answerA, { one: { loading: false } }).cache.count() = 2)
    check("card: the safe area is 5 percent of the screen", InfoPanelSafeLeft() = 96 and InfoPanelSafeBottom() = 54)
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

    ' ---- Fire's detail line: year, genres and runtime, a middle dot between
    dot = " " + Chr(183) + " "
    check("details: all three parts", InfoPanelDetailLine(1999, ["Drama", "Sci-Fi"], 90) = "1999" + dot + "Drama, Sci-Fi" + dot + "90 min")
    check("details: a missing part is left out", InfoPanelDetailLine(invalid, ["Drama"], 90) = "Drama" + dot + "90 min" and InfoPanelDetailLine(1999, [], invalid) = "1999" and InfoPanelDetailLine(invalid, invalid, 5) = "5 min")
    check("details: nothing is an empty line; odd types are ignored", InfoPanelDetailLine(invalid, [], invalid) = "" and InfoPanelDetailLine("1999", "Drama", "90") = "" and InfoPanelDetailLine(invalid, [5, "Drama", invalid], invalid) = "Drama")

    ' ---- the cue at an edge of the overview
    check("cue: more above once scrolled, more below until the last view", InfoPanelMoreAbove(3) and not InfoPanelMoreAbove(0) and InfoPanelMoreBelow(0, 12, 6) and not InfoPanelMoreBelow(6, 12, 6) and not InfoPanelMoreBelow(0, 4, 4))

    ' ---- the card's layout: bottom-left in the safe area, auto height, rows stacked
    full = InfoPanelLayout({ titleHeight: 130, episode: true, details: true, overviewLines: 6, loading: false }, 36)
    bare = InfoPanelLayout({ titleHeight: 0, episode: false, details: false, overviewLines: 0, loading: false }, 36)
    check("layout: anchored at the safe area's bottom-left", full.x = 96 and full.y + full.height = 1080 - 54 and bare.x = 96 and bare.y + bare.height = 1026)
    check("layout: auto height (a bare card is shorter)", bare.height < full.height and bare.y > full.y)
    check("layout: the rows follow one another, in order, without overlap", full.rows.channel.y < full.rows.title.y and full.rows.title.y >= full.rows.channel.y + full.rows.channel.height and full.rows.episode.y >= full.rows.title.y + full.rows.title.height and full.rows.time.y >= full.rows.episode.y + full.rows.episode.height and full.rows.details.y >= full.rows.time.y + full.rows.time.height and full.rows.overview.y >= full.rows.details.y + full.rows.details.height and full.rows.hint.y >= full.rows.overview.y + full.rows.overview.height)
    check("layout: the card ends one padding below the hint", full.height = full.rows.hint.y + full.rows.hint.height + InfoPanelPadY() and full.rows.channel.y = InfoPanelPadY())
    check("layout: the overview window is six whole lines", full.rows.overview.height = 216)
    check("layout: rows the spec leaves out are absent", not bare.rows.doesExist("episode") and not bare.rows.doesExist("details") and not bare.rows.doesExist("overview") and not bare.rows.doesExist("skeleton") and bare.rows.doesExist("hint"))
    check("layout: a two-line title has its height, and a title not yet laid out one line's", full.rows.title.height = 130 and bare.rows.title.height = 56)
    check("layout: rows are 12 px apart", bare.rows.title.y = bare.rows.channel.y + bare.rows.channel.height + 12 and bare.rows.hint.y = bare.rows.time.y + bare.rows.time.height + 12)
    loading = InfoPanelLayout({ titleHeight: 56, episode: false, details: false, overviewLines: 0, loading: true }, 36)
    check("layout: three placeholder bars stand in while loading and there is no overview", loading.rows.doesExist("skeleton") and loading.rows.skeleton.height = 104 and loading.height = bare.height + 8 + 104 + 12)
    withText = InfoPanelLayout({ titleHeight: 56, episode: false, details: false, overviewLines: 3, loading: true }, 36)
    check("layout: no placeholder once there is an overview", not withText.rows.doesExist("skeleton") and withText.rows.overview.height = 108)
    check("layout: an overview with no line height measured yet has no window", not InfoPanelLayout({ titleHeight: 56, episode: false, details: false, overviewLines: 3, loading: false }, 0).rows.doesExist("overview"))
    check("layout: the text width is the card's less the padding on both sides", full.innerWidth = full.width - 2 * full.innerX)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
