' Headless test for boxed values. On a Roku, a value read out of an array or an associative array (or returned through `as object`
' or `as dynamic`) is boxed: type() says "roInvalid", "roInt", "roString" ... where the headless interpreter says "Invalid", "Integer",
' "String" ... for the same unboxed value. The interpreter can make boxed values (box(), CreateObject("roInt")), so the paths that
' crashed or went wrong on a device are run here with them: DemoDays (the launch crash, "Unable to cast roInvalid to Integer"), the
' kid ceiling (it must still fail closed) and the rating facts. Prints one FAIL line per failed check and a DONE line.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function boxedInvalid() as dynamic
    return box(invalid)
end function

' A film with the rating facts of `rating`, as the snapshot builder gives them.
function film(rating as dynamic) as object
    return { isEpisode: false, ratingFacts: RatingFactsOf(rating) }
end function

sub main()
    m.total = 0
    m.failed = 0

    ' The preconditions: this interpreter really produces the boxed type names.
    check("box(invalid) is roInvalid", box(invalid) = invalid)
    check("box(5) is roInt", (type(box(5)) = "Integer" or type(box(5)) = "roInt" or type(box(5)) = "roInteger"))
    check("box(2.5) is roFloat", (type(box(2.5)) = "Float" or type(box(2.5)) = "roFloat"))
    check("box(2.5#) is roDouble", (type(box(2.5#)) = "Double" or type(box(2.5#)) = "roDouble" or type(box(2.5#)) = "Float" or type(box(2.5#)) = "roFloat"))
    check("box(5&) is roLongInteger", (type(box(5&)) = "LongInteger" or type(box(5&)) = "roLongInteger"))
    check("box(true) is roBoolean", (type(box(true)) = "Boolean" or type(box(true)) = "roBoolean"))
    check("box of a string is roString", (type(box("x")) = "String" or type(box("x")) = "roString"))
    check("CreateObject roInt is roInt", (type(CreateObject("roInt")) = "Integer" or type(CreateObject("roInt")) = "roInt" or type(CreateObject("roInt")) = "roInteger"))
    check("CreateObject roInvalid is roInvalid", CreateObject("roInvalid") = invalid)
    check("a boxed invalid still equals invalid", boxedInvalid() = invalid)
    check("a boxed invalid is not <> invalid", not (boxedInvalid() <> invalid))

    ' DemoDays with boxed invalid (a slate) and boxed numbers: the crash on launch.
    midnight = 1762578000000#
    slate = [box(1440), boxedInvalid()]
    film1 = [box(1440), box(1)]
    check("the slate segment really holds a boxed invalid", slate[1] = invalid)
    days = DemoDays(midnight, [slate, film1])
    check("DemoDays: day 1 has one block", days[0].blocks.count() = 1)
    check("DemoDays: a boxed invalid is a slate", days[0].blocks[0].itemId = invalid)
    check("DemoDays: a boxed number is an item", days[1].blocks[0].itemId = DemoItemId(1))
    straddle = DemoDays(midnight, [[box(2160), box(2)], [box(720), boxedInvalid()]])
    check("DemoDays: an item crossing midnight is in both days", straddle[0].blocks[0].itemId = DemoItemId(2) and straddle[1].blocks[0].itemId = DemoItemId(2))
    check("DemoDays: the carried offset is the part already aired", straddle[1].blocks[0].mediaStartOffsetMs = 1440# * 60000#)
    check("DemoDays: the boxed slate after it stays a slate", straddle[1].blocks[1].itemId = invalid)

    ' The rating facts of a boxed invalid are those of no rating.
    facts = RatingFactsOf(boxedInvalid())
    check("a boxed invalid rating reads as none", facts.kind = "none" and facts.absent)
    check("a boxed invalid is not a string", not RatingIsString(boxedInvalid()))
    check("a boxed string is a string", RatingIsString(box("PG")))
    check("a boxed string is rated", RatingFactsOf(box("PG")).name = "PG")

    ' The kid ceiling. No ceiling (a boxed invalid, as it comes out of a settings object) is level 7 (kid-hold-6): a TV-Y7 film passes, a PG one does not.
    check("boxed no ceiling: TV-Y7 passes", KidHoldPassesCeiling(film("TV-Y7"), invalid, boxedInvalid()))
    check("boxed no ceiling: PG is held out", not KidHoldPassesCeiling(film("PG"), invalid, boxedInvalid()))
    check("boxed no ceiling: TV-PG is held out", not KidHoldPassesCeiling(film("TV-PG"), invalid, boxedInvalid()))
    check("boxed no ceiling: R is held out", not KidHoldPassesCeiling(film("R"), invalid, boxedInvalid()))
    ' Fail closed: a film with no rating (a boxed invalid) never passes.
    check("an unrated film (boxed invalid) fails closed", not KidHoldPassesCeiling(film(boxedInvalid()), invalid, "PG"))
    check("an unrated film (boxed invalid) fails closed with no ceiling", not KidHoldPassesCeiling(film(boxedInvalid()), invalid, boxedInvalid()))
    check("a film whose rating is the empty string fails closed", not KidHoldPassesCeiling(film(""), invalid, "PG"))
    ' An episode whose series ID is a boxed invalid has no series: it is checked on its own rating.
    episode = { isEpisode: true, seriesId: boxedInvalid(), ratingFacts: RatingFactsOf("G") }
    check("an episode with a boxed invalid series ID is checked on its own rating", KidHoldPassesCeiling(episode, invalid, "PG"))
    ' An episode with a series ID but no series in the snapshot fails closed.
    orphan = { isEpisode: true, seriesId: box("series-x"), ratingFacts: RatingFactsOf("G") }
    check("an episode whose series is missing fails closed", not KidHoldPassesCeiling(orphan, invalid, "PG"))
    ' A rating the hold reads from a boxed string.
    check("a boxed ceiling string is read", KidHoldRank(box("TV-PG")) = 2)
    check("a boxed invalid has no kid tier", KidHoldRank(boxedInvalid()) = invalid)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
