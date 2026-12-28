' Headless tests of source/ui/SyncScreen.bs: what the loading screen says for each phase of a library load, in Fire's words, and the old cards behind the switch. Synthetic values only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function near(a as float, b as float) as boolean
    return abs(a - b) < 0.0001
end function

sub main()
    m.total = 0
    m.failed = 0

    check("the switch is on: Fire's words and screen", SyncScreenFireCopy())
    check("the phases are the five of a load", SyncScreenPhases().count() = 5)
    waiting = SyncScreenModel("waiting", invalid, 0.6, true)
    check("waiting for the network says so, with an empty bar and no button", waiting.count = "Waiting for your network" + chr(8230) and waiting.fraction = 0 and waiting.showBar and waiting.button = "")

    ' ---- the count line ----
    check("a known total reads N of M programmes", SyncScreenCountText(40, 200) = "40 of 200 programmes" and SyncScreenCountText(0, 200) = "0 of 200 programmes")
    check("the word is singular only next to 1", SyncScreenCountText(1, 1) = "1 of 1 programme" and SyncScreenCountText(0, 1) = "0 of 1 programme" and SyncScreenCountText(2, 2) = "2 of 2 programmes")
    check("no total reads N programmes so far", SyncScreenCountText(7, invalid) = "7 programmes so far" and SyncScreenCountText(1, 0) = "1 programme so far" and SyncScreenCountText(0, invalid) = "0 programmes so far")
    check("a count above the total (a total that has not caught up) reads so far, never N of a smaller M", SyncScreenCountText(250, 200) = "250 programmes so far")
    check("a value that is not a whole count reads as nothing", SyncScreenCountText("x", 5.5) = "0 programmes so far" and SyncScreenCountText(-3, -1) = "0 programmes so far")

    ' ---- the bar ----
    check("the fraction is read over the declared total", near(SyncScreenFraction(50, 200, 0.0), 0.25) and near(SyncScreenFraction(100, 200, 0.0), 0.5))
    check("the fraction never goes back when the next library raises the total", near(SyncScreenFraction(200, 400, 0.9), 0.9) and near(SyncScreenFraction(200, 400, 0.0), 0.5))
    check("the fraction is capped below full while reading, and no total yet keeps what was shown", near(SyncScreenFraction(500, 200, 0.0), SyncScreenWalkCap()) and near(SyncScreenFraction(200, 200, 0.0), SyncScreenWalkCap()) and near(SyncScreenFraction(5, invalid, 0.3), 0.3) and near(SyncScreenFraction(5, 0, 0.0), 0.0) and near(SyncScreenFraction(1, 2, 7.0), SyncScreenWalkCap()) and SyncScreenWalkCap() < 1.0)

    ' ---- the screen for each phase ----
    starting = SyncScreenModel("starting", invalid, invalid)
    check("starting: Fire's headline, the asking line, an empty bar track, no count, nothing to press", starting.headline = "Getting your library ready" and starting.line = "Asking your server for your library…" and starting.count = "" and starting.showBar and near(starting.fraction, 0.0) and starting.button = "")
    walking = SyncScreenModel("walking", { items: 40, declaredItems: 200, series: 3, collections: 1 }, 0.0)
    check("walking with a total: the line, the count and the bar", walking.headline = "Getting your library ready" and walking.line = "This can take a few minutes." and walking.count = "40 of 200 programmes" and walking.showBar and near(walking.fraction, 0.2) and walking.button = "")
    unknown = SyncScreenModel("walking", { items: 12, series: 0, collections: 0 }, 0.0)
    check("walking before any total: programmes so far and an empty bar track", unknown.count = "12 programmes so far" and unknown.showBar and near(unknown.fraction, 0.0))
    choosing = SyncScreenModel("choosing", {}, 0.4)
    check("choosing: Building your channels, an empty bar track (Fire's unknown-length bar), no count", choosing.headline = "Building your channels…" and choosing.count = "" and choosing.showBar and near(choosing.fraction, 0.0) and choosing.button = "")
    once = "This only happens once and can take a few minutes."
    first = SyncScreenModel("starting", invalid, invalid, true)
    check("first sync, starting: Fire's second line, and what is being asked under the bar", first.line = once and first.count = "Asking your server for your library…")
    first = SyncScreenModel("walking", { items: 40, declaredItems: 200 }, 0.0, true)
    check("first sync, reading: Fire's second line over the count", first.line = once and first.count = "40 of 200 programmes")
    check("first sync, building and failed say neither", SyncScreenModel("choosing", {}, 0.4, true).line = "" and SyncScreenModel("failed", invalid, 0.8, true).line = "" and SyncScreenModel("failed", invalid, 0.8, true).count = "")
    failed = SyncScreenModel("failed", invalid, 0.8)
    check("failed: Fire's headline and a Retry button, no bar", failed.headline = "Your library isn't ready yet" and failed.button = "Retry" and not failed.showBar and near(failed.fraction, 0.0) and failed.count = "")
    check("an unknown phase reads as starting, and a progress that is not a record as nothing yet", SyncScreenModel("weird", invalid, invalid).line = "Asking your server for your library…" and SyncScreenModel(invalid, "x", invalid).headline = "Getting your library ready" and SyncScreenModel("walking", "x", invalid).count = "0 programmes so far")
    for each phase in SyncScreenPhases()
        shown = SyncScreenModel(phase, { items: 5, declaredItems: 10 }, 0.0)
        check(phase + " has a headline and a fraction in 0 to 1", shown.headline <> "" and shown.fraction >= 0 and shown.fraction <= 1)
    end for

    ' ---- the floor across a whole load (behaviour, not source text) ----
    floor = SyncScreenNextFloor("starting", 0.0, 0.7)
    check("a load that starts begins at 0, whatever was shown before", near(floor, 0.0))
    floor = SyncScreenNextFloor("walking", SyncScreenFraction(100, 400, floor), floor)
    check("reading raises the floor", near(floor, 0.25))
    floor = SyncScreenNextFloor("walking", SyncScreenFraction(50, 400, floor), floor)
    check("a smaller fraction never lowers it", near(floor, 0.25))
    floor = SyncScreenNextFloor("walking", SyncScreenFraction(400, 400, floor), floor)
    check("reading everything holds under full", near(floor, SyncScreenWalkCap()))
    check("a failure at 60% and a Retry start over, and so does the load after choosing", near(SyncScreenNextFloor("failed", 0.0, 0.6), 0.0) and near(SyncScreenNextFloor("starting", 0.0, 0.0), 0.0) and near(SyncScreenNextFloor("choosing", 0.0, SyncScreenWalkCap()), 0.0))
    check("two libraries: the second one's larger total does not move the bar back, and it is never full", near(SyncScreenFraction(200, 400, SyncScreenFraction(200, 200, 0.0)), SyncScreenWalkCap()) and SyncScreenFraction(399, 400, 0.0) < 1.0)
    check("a floor that is not a number reads as 0", near(SyncScreenNextFloor("walking", 0.1, invalid), 0.1) and near(SyncScreenNextFloor("walking", 0.1, "x"), 0.1))
    check("the flip from N of M to N so far when more is read than was declared", SyncScreenCountText(10, 10) = "10 of 10 programmes" and SyncScreenCountText(11, 10) = "11 programmes so far")

    ' ---- the old cards behind the switch ----
    check("old: the cards word for word", SyncScreenOldModel("starting", invalid, invalid, invalid).line = "Starting" and SyncScreenOldModel("walking", 5, 2, 1).line = "5 titles, 2 series, 1 collections" and SyncScreenOldModel("choosing", 0, 0, 0).line = "Choosing your channels" and SyncScreenOldModel("starting", 0, 0, 0).headline = "Loading your library")
    oldFailed = SyncScreenOldModel("failed", 0, 0, 0)
    check("old: the failed card is StationBreak with OK to retry and no button", oldFailed.headline = "StationBreak" and oldFailed.line = "Your library could not be loaded. Press OK to try again" and oldFailed.button = "" and not oldFailed.showBar)
    check("old: no count or bar on any phase", not SyncScreenOldModel("walking", 5, 2, 1).showBar and SyncScreenOldModel("walking", 5, 2, 1).count = "")

    ' ---- no copy carries an address, a token or an id ----
    for each phase in SyncScreenPhases()
        text = FormatJson(SyncScreenModel(phase, { items: 1, declaredItems: 2 }, 0.0))
        check(phase + " copy is plain words", instr(1, text, "http") = 0 and instr(1, text, "token") = 0)
    end for

    check("a later launch stands by while asking and while building", SyncScreenStandsBy("starting", false, false) and SyncScreenStandsBy("choosing", false, false))
    check("the first sync, and a load that reads the libraries, keep the progress card", not SyncScreenStandsBy("starting", true, true) and not SyncScreenStandsBy("starting", true, false) and not SyncScreenStandsBy("walking", false, false) and not SyncScreenStandsBy("choosing", false, true))
    check("a failure and a wait for the network keep their cards", not SyncScreenStandsBy("failed", false, false) and not SyncScreenStandsBy("waiting", false, false))
    check("chosen libraries gone from the server stop the picture", SyncLibrariesGone({ ok: false, reason: "NoLibraries", why: "chosenGone" }) and SyncLibrariesGone({ ok: false, reason: "NoLibraries", why: "noVideoLibraries" }))
    check("an unreadable choice, another failure or a good walk does not", not SyncLibrariesGone({ ok: false, reason: "NoLibraries", why: "choiceUnreadable" }) and not SyncLibrariesGone({ ok: false, reason: "Timeout" }) and not SyncLibrariesGone({ ok: true }) and not SyncLibrariesGone(invalid))
    check("a reason or a why that is not a word does not", not SyncLibrariesGone({ ok: false, reason: 4, why: "chosenGone" }) and not SyncLibrariesGone({ ok: false, reason: "NoLibraries", why: invalid }))
    gone = { ok: false, reason: "NoLibraries", why: "chosenGone" }
    check("a walk that finds them gone sets it, the first time and again", SyncLibrariesAfter(false, gone) and SyncLibrariesAfter(true, gone))
    check("another failure or no answer leaves it as it was", SyncLibrariesAfter(true, { ok: false, reason: "Timeout" }) and SyncLibrariesAfter(true, invalid) and not SyncLibrariesAfter(false, { ok: false, reason: "Timeout" }))
    check("a walk that reads them clears it", not SyncLibrariesAfter(true, { ok: true }) and not SyncLibrariesAfter(false, { ok: true }))
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
