' Which stand-by screen LiveScene shows for a signed-in load with no channel (#357): chooseEmptyScreen is that choice, cut from the compiled scene by the runner.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub showRestStan(kind as string, channelNumber as dynamic, detail as string, fallbackTitle as string, fallbackLine as string)
    m.shown = { kind: kind, detail: detail, line: fallbackLine }
end sub

function choice(lineup as object) as object
    m.shown = invalid
    chooseEmptyScreen({ lineup: lineup })
    return m.shown
end function

sub main()
    m.total = 0
    m.failed = 0

    small = choice({ tooSmall: true })
    check("a too-small library gets its own screen, with that screen's own line", small.kind = "tooSmall" and small.detail = "")
    model = StanScreenModel(small.kind, invalid, small.detail)
    check("which says OK retries and what a channel needs", model.status = "LIBRARY TOO SMALL. OK TO TRY AGAIN" and model.detail = "NEEDS 5 CHANNELS OF ABOUT 12 HOURS OF VIDEO")
    check("and so does its card", instr(1, small.line, "about 12 hours of video") > 0 and instr(1, small.line, "Press OK") > 0)

    for each lineup in [{ tooSmall: false }, {}]
        other = choice(lineup)
        check("otherwise: no channels, OK to try again", other.kind = "noChannels" and other.detail = "OK to try again")
    end for

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
