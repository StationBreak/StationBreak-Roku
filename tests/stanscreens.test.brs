' Headless tests of source/ui/StanScreens.bs: Fire's words and layout for each stand-by screen. Synthetic values only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub main()
    m.total = 0
    m.failed = 0

    check("eight kinds", StanKinds().count() = 8)
    for each kind in StanKinds()
        model = StanScreenModel(kind, 5, invalid)
        check(kind + " has a model", model <> invalid)
        if model <> invalid
            check(kind + " names an image under images/stan", Left(StanArtFile(model.art), 17) = "pkg:/images/stan/" and Right(StanArtFile(model.art), 8) = "_fhd.png")
            check(kind + " has one or two headline lines", model.headline.count() = 1 or model.headline.count() = 2)
            check(kind + " copy is upper case", model.status = UCase(model.status))
        end if
    end for
    check("an unknown art name is no file", StanArtFile("x") = "")
    check("an unknown kind is nothing", StanScreenModel("x", invalid, invalid) = invalid)

    tuning = StanScreenModel("tuning", 212, invalid)
    check("tuning is Please stand by over the channel", tuning.headline[0] = "PLEASE" and tuning.headline[1] = "STAND BY" and tuning.status = "TUNING CHANNEL 212")
    check("tuning with no number has no number", StanScreenModel("tuning", invalid, invalid).status = "TUNING CHANNEL")
    check("tuning layout: two lines at 470 and 620, status 744, detail 788", tuning.baseY = 470 and tuning.statusY = 744 and tuning.detailY = 788)
    check("building and starting words", StanScreenModel("building", invalid, invalid).status = "BUILDING YOUR CHANNELS" and StanScreenModel("starting", invalid, invalid).status = "WARMING UP")

    off = StanScreenModel("offAir", invalid, "Order in the Court")
    check("off air is one line on the off-air art", off.headline[0] = "GONE TO BED" and off.headline.count() = 1 and StanArtFile(off.art) = "pkg:/images/stan/off-air_fhd.png")
    check("off air layout: headline 545, status 669, detail 713", off.baseY = 545 and off.statusY = 669 and off.detailY = 713)
    check("off air status and an upper-cased detail", off.status = "OFF THE AIR" and off.detail = "ORDER IN THE COURT")

    trouble = StanScreenModel("trouble", invalid, "")
    check("trouble words", trouble.headline[0] = "WELL, THAT'S" and trouble.headline[1] = "NOT RIGHT" and trouble.status = "TECHNICAL DIFFICULTIES" and trouble.detail = "PLAYING SOMETHING ELSE SHORTLY")
    check("difficulties keeps Fire's line over a channel name", StanScreenModel("trouble", invalid, "Order in the Court").detail = "PLAYING SOMETHING ELSE SHORTLY")
    check("trouble is on the difficulties art", StanArtFile(trouble.art) = "pkg:/images/stan/difficulties_fhd.png")
    check("no channels and no libraries words", StanScreenModel("noChannels", invalid, invalid).status = "NO CHANNELS YET" and StanScreenModel("noLibraries", invalid, invalid).headline[1] = "THE SHELF")
    check("no libraries says where to choose them, as Fire", StanScreenModel("noLibraries", invalid, "").detail = "BACK, THEN MENU " + chr(8250) + " SETTINGS " + chr(8250) + " LIBRARIES")
    small = StanScreenModel("tooSmall", invalid, "")
    check("a too-small library says why", small.status = "LIBRARY TOO SMALL. OK TO TRY AGAIN" and small.detail = "A CHANNEL NEEDS ABOUT 12 HOURS OF VIDEO")
    check("a non-string detail is ignored", StanScreenModel("noChannels", invalid, 5).detail = "")

    check("welcome greets by the hour", StanHostModel("welcome", 5).line = "MORNING! LET'S TUNE IN" and StanHostModel("welcome", 12).line = "AFTERNOON! LET'S TUNE IN" and StanHostModel("welcome", 17).line = "EVENING! LET'S TUNE IN" and StanHostModel("welcome", 4).line = "EVENING! LET'S TUNE IN")
    moods = { signInIdle: "awake", signInBusy: "tuning", shrug: "lost", welcome: "awake", serverIdle: "awake", serverTesting: "tuning", serverFound: "content", serverFailed: "lost", quickConnect: "awake", signInFailed: "lost", signedIn: "awake", librariesIn: "cheer", librariesChoosing: "awake", librariesBusy: "tuning", librariesEmpty: "lost", standingBy: "awake" }
    for each cue in moods
        host = StanHostModel(cue, 9)
        check(cue + " shows its mood", host <> invalid and host.file = "pkg:/images/art/stan-" + moods[cue] + ".png")
    end for
    lines = { signInIdle: "PUT YOUR FEET UP", signInBusy: "ONE SEC" + chr(8230), shrug: "", serverIdle: "WHAT'S ON TONIGHT?", serverTesting: "FIDDLING WITH THE AERIAL", serverFound: "THERE IT IS!", serverFailed: "CAN'T PICK IT UP", quickConnect: "TAKE YOUR TIME", signInFailed: "DIDN'T TAKE. AGAIN?", signedIn: "STILL HERE", librariesIn: "YOU'RE IN!", librariesChoosing: "WHAT ARE WE SHOWING?", librariesBusy: "STAND BY" + chr(8230), librariesEmpty: "NOTHING ON THE SHELF", standingBy: "" }
    for each cue in lines
        check(cue + " says Fire's line", StanHostModel(cue, 9).line = lines[cue])
    end for
    for each pair in [[LibraryPickerPhaseLoading(), "librariesBusy"], [LibraryPickerPhaseSaving(), "librariesBusy"], [LibraryPickerPhaseNoLibraries(), "librariesEmpty"], [LibraryPickerPhaseLoadFailed(), "librariesEmpty"], [LibraryPickerPhaseSaveFailed(), "shrug"], [LibraryPickerPhaseChoosing(), "librariesChoosing"]]
        check("libraries " + pair[0], StanLibrariesCue(pair[0], false) = pair[1])
    end for
    check("the cheer is only over the list", StanLibrariesCue("choosing", true) = "librariesIn" and StanLibrariesCue("saveFailed", true) = "shrug" and StanLibrariesCue("loading", true) = "librariesBusy")
    for each pair in [["starting", "WARMING UP THE CHANNELS", "tuning"], ["walking", "WARMING UP THE CHANNELS", "tuning"], ["choosing", "BUILDING YOUR CHANNELS", "tuning"], ["failed", "BIT OF TROUBLE", "lost"], ["waiting", "NO SIGNAL. STILL TRYING" + chr(8230), "lost"]]
        host = StanHostModel(StanSyncCue(pair[0]), 9)
        check("first sync " + pair[0], host <> invalid and host.line = pair[1] and host.file = "pkg:/images/art/stan-" + pair[2] + ".png")
    end for
    sleeper = StanHostAt(StanHostModel("serverIdle", 9), 60)
    check("after 60 s with no key he sleeps, with no line", sleeper.file = "pkg:/images/art/stan-asleep.png" and sleeper.line = "")
    check("not before", StanHostAt(StanHostModel("serverIdle", 9), 59).file = "pkg:/images/art/stan-awake.png")
    check("never while busy", StanHostAt(StanHostModel("firstSyncBusy", 9), 600).file = "pkg:/images/art/stan-tuning.png")
    check("an unknown cue is nothing", StanHostModel("x", 9) = invalid and StanHostModel("", 9) = invalid)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
