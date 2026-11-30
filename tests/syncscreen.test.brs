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
    check("the phases are the four of a load", SyncScreenPhases().count() = 4)

    ' ---- the count line ----
    check("a known total reads N of M programmes", SyncScreenCountText(40, 200) = "40 of 200 programmes" and SyncScreenCountText(0, 200) = "0 of 200 programmes")
    check("the word is singular only next to 1", SyncScreenCountText(1, 1) = "1 of 1 programme" and SyncScreenCountText(0, 1) = "0 of 1 programme" and SyncScreenCountText(2, 2) = "2 of 2 programmes")
    check("no total reads N programmes so far", SyncScreenCountText(7, invalid) = "7 programmes so far" and SyncScreenCountText(1, 0) = "1 programme so far" and SyncScreenCountText(0, invalid) = "0 programmes so far")
    check("a count above the total (a total that has not caught up) reads so far, never N of a smaller M", SyncScreenCountText(250, 200) = "250 programmes so far")
    check("a value that is not a whole count reads as nothing", SyncScreenCountText("x", 5.5) = "0 programmes so far" and SyncScreenCountText(-3, -1) = "0 programmes so far")

    ' ---- the bar ----
    check("the fraction is read over the declared total", near(SyncScreenFraction(50, 200, 0.0), 0.25) and near(SyncScreenFraction(200, 200, 0.0), 1.0))
    check("the fraction never goes back when the next library raises the total", near(SyncScreenFraction(200, 400, 0.9), 0.9) and near(SyncScreenFraction(200, 400, 0.0), 0.5))
    check("the fraction is capped at 1 and has no total yet keeps what was shown", near(SyncScreenFraction(500, 200, 0.0), 1.0) and near(SyncScreenFraction(5, invalid, 0.3), 0.3) and near(SyncScreenFraction(5, 0, 0.0), 0.0) and near(SyncScreenFraction(1, 2, 7.0), 1.0))

    ' ---- the screen for each phase ----
    starting = SyncScreenModel("starting", invalid, invalid)
    check("starting: Fire's headline, the asking line, no count, no bar, nothing to press", starting.headline = "Getting your library ready" and starting.line = "Asking your server for your library…" and starting.count = "" and not starting.showBar and starting.button = "")
    walking = SyncScreenModel("walking", { items: 40, declaredItems: 200, series: 3, collections: 1 }, 0.0)
    check("walking with a total: the line, the count and the bar", walking.headline = "Getting your library ready" and walking.line = "This can take a few minutes." and walking.count = "40 of 200 programmes" and walking.showBar and near(walking.fraction, 0.2) and walking.button = "")
    unknown = SyncScreenModel("walking", { items: 12, series: 0, collections: 0 }, 0.0)
    check("walking before any total: programmes so far and no bar", unknown.count = "12 programmes so far" and not unknown.showBar)
    choosing = SyncScreenModel("choosing", {}, 0.4)
    check("choosing: Building your channels, a full bar, no count", choosing.headline = "Building your channels…" and choosing.count = "" and near(choosing.fraction, 1.0) and choosing.button = "")
    failed = SyncScreenModel("failed", invalid, 0.8)
    check("failed: Fire's headline and a Retry button, no bar", failed.headline = "Your library isn't ready yet" and failed.button = "Retry" and not failed.showBar and near(failed.fraction, 0.0) and failed.count = "")
    check("an unknown phase reads as starting, and a progress that is not a record as nothing yet", SyncScreenModel("weird", invalid, invalid).line = "Asking your server for your library…" and SyncScreenModel(invalid, "x", invalid).headline = "Getting your library ready" and SyncScreenModel("walking", "x", invalid).count = "0 programmes so far")
    for each phase in SyncScreenPhases()
        shown = SyncScreenModel(phase, { items: 5, declaredItems: 10 }, 0.0)
        check(phase + " has a headline and a fraction in 0 to 1", shown.headline <> "" and shown.fraction >= 0 and shown.fraction <= 1)
    end for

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

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
