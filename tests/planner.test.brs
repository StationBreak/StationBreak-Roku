' Headless tests of source/core/PlannerSelection.bs (engine catch-up 5b), the port's own cases over curation.helpers.brs libraries:
' the reference's cases of this selection are refreshes of a stored lineup (LineupPlannerTest.kt), which come with #259.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function rulesOf(genre as string, maxRating = "" as string) as object
    ceiling = ""
    if len(maxRating) > 0
        ceiling = "'maxRating':'" + maxRating + "',"
    end if
    text = "{'formatVersion':1,'seed':'0','sources':[{'type':'genre','name':'" + genre + "'}]," + ceiling + "'timing':{'broadcastDay':{'utcOffsetMinutes':0}}}"
    return RulesReadText(text.replace("'", Chr(34))).rules
end function

function recipeOf(key as string, band as string, number as integer, genre as string, options = {} as object) as object
    input = { key: key, name: "N", personality: "P", band: band, number: number, optIn: false, sources: [{ kind: "genre", name: genre }], exclusions: [], maxRating: invalid, ordering: invalid, collectionHints: [] }
    input.append(options)
    made = RecipeNextNew(input)
    if not made.ok
        check("recipe " + key + ": " + made.reason, false)
    end if
    return made.value
end function

function starterOf(recipe as object, genre as string, options = {} as object) as object
    ceiling = ""
    if recipe.maxRating <> invalid
        ceiling = recipe.maxRating
    end if
    starter = { recipe: recipe, number: recipe.number, state: invalid, consent: false, rules: rulesOf(genre, ceiling) }
    starter.append(options)
    return starter
end function

' 6 shows of 3 one-hour episodes a genre: enough to qualify (12 hours, 6 titles).
sub fill(lib as object, genre as string, count = 6 as integer, rating = "TV-14" as string)
    for i = 1 to count
        addShow(lib, 3, { genres: [genre], rating: rating })
    end for
end sub

function planOf(lib as object, starters as object, options = {} as object) as object
    recipes = []
    for each starter in starters
        recipes.push(starter.recipe)
    end for
    plan = { snapshot: snapshotOf(lib), boundaryMs: 0#, utcOffsetMinutes: 0, household: true, catalog: { recipes: recipes, leftovers: [], everKidSafeKeys: [], kidsKeysNowFamily: [] } }
    plan.append(options)
    return plan
end function

function isOn(picked as object, key as string) as boolean
    return RulesNameIn("starter:" + key, picked.on)
end function

function reason(picked as object, key as string) as string
    text = picked.shelf["starter:" + key]
    if text = invalid
        return ""
    end if
    return text
end function

sub choiceTests()
    lib = library()
    fill(lib, "western")
    fill(lib, "horror")
    fill(lib, "comedy", 1)
    west = recipeOf("west", "genre", 310, "western")
    scary = recipeOf("scary", "genre", 320, "horror")
    thin = recipeOf("thin", "genre", 330, "comedy")
    none = recipeOf("none", "genre", 350, "musical")
    late = recipeOf("late", "premium", 504, "horror", { optIn: true })
    starters = [starterOf(west, "western"), starterOf(scary, "horror"), starterOf(thin, "comedy"), starterOf(none, "musical"), starterOf(late, "horror")]
    plan = planOf(lib, starters)
    picked = PlannerFirstChoice(plan, starters)
    check("a filled recipe is on", isOn(picked, "west") and isOn(picked, "scary"))
    check("a thin one is not", not isOn(picked, "thin"))
    check("and says so", reason(picked, "thin") = "tooThin")
    check("an empty one", reason(picked, "none") = "empty")
    check("an opt-in one is never picked", reason(picked, "late") = "optIn")

    starters[2].state = "on"
    starters[0].state = "userHidden"
    starters[4].state = "on"
    picked = PlannerFirstChoice(plan, starters)
    check("one the viewer switched on is on, thin or not", isOn(picked, "thin"))
    check("a hidden one is in neither list", not isOn(picked, "west") and reason(picked, "west") = "")
    check("an opt-in one without consent stays off", not isOn(picked, "late") and reason(picked, "late") = "optIn")
    starters[4].consent = true
    check("with consent it is on", isOn(PlannerFirstChoice(plan, starters), "late"))

    starters[1].number = invalid
    check("no number, no air", reason(PlannerFirstChoice(plan, starters), "scary") = "noNumber")
    starters[1].number = 320
    starters[1].state = "shelf"
    check("a renumbered one is still picked", isOn(PlannerFirstChoice(plan, starters), "scary"))
end sub

sub seasonAndCeilingTests()
    lib = library()
    fill(lib, "horror")
    snow = recipeOf("snow", "seasonal", 900, "horror", { season: "christmas" })
    starters = [starterOf(snow, "horror")]
    ' 25 December 2026 and 1 June 2026, UTC.
    check("in season", isOn(PlannerFirstChoice(planOf(lib, starters, { boundaryMs: 1798156800000# }), starters), "snow"))
    check("out of season", reason(PlannerFirstChoice(planOf(lib, starters, { boundaryMs: 1780272000000# }), starters), "snow") = "empty")

    lib = library()
    fill(lib, "adventure", 6, "R")
    moved = recipeOf("moved", "genre", 310, "adventure")
    starters = [starterOf(moved, "adventure")]
    check("an R show on a grown-up number", isOn(PlannerFirstChoice(planOf(lib, starters), starters), "moved"))
    starters[0].number = 40
    check("none in the family band", reason(PlannerFirstChoice(planOf(lib, starters), starters), "moved") = "empty")

    lib = library()
    fill(lib, "cartoon", 6, "TV-MA")
    tots = recipeOf("tots", "kids", 10, "cartoon", { maxRating: "PG" })
    starters = [starterOf(tots, "cartoon")]
    check("a kid channel takes no adult show", reason(PlannerFirstChoice(planOf(lib, starters), starters), "tots") = "empty")
end sub

sub roomTests()
    lib = library()
    fill(lib, "western")
    starters = []
    for i = 1 to 50
        starters.push(starterOf(recipeOf("w" + i.toStr(), "genre", 299 + i, "western"), "western"))
    end for
    picked = PlannerFirstChoice(planOf(lib, starters), starters)
    ' One library: fifty channels over six shows share them, so only those it can fill are on, never more than the planner's picks.
    check("never more than the picks", picked.on.count() <= LineupPlannerPicks() and picked.on.count() > 0)
    check("every other one says why", picked.on.count() + picked.shelf.count() = 50)
end sub

' The whole first choice: numbers, order and the empty library.
sub lineupTests()
    lib = library()
    fill(lib, "western")
    fill(lib, "horror")
    west = recipeOf("west", "genre", 310, "western")
    scary = recipeOf("scary", "genre", 320, "horror")
    tots = recipeOf("tots", "kids", 10, "western", { maxRating: "PG" })
    catalog = { recipes: [scary, west, tots], leftovers: [], everKidSafeKeys: ["tots"], kidsKeysNowFamily: [] }
    input = { snapshot: snapshotOf(lib), serverId: "000000000000000000000000000000f1", utcOffsetMinutes: 0, boundaryMs: 0#, household: true, catalog: catalog, choices: [] }
    built = PlannerFirstLineup(input)
    check("on, in number order", onText(built) = "starter:west@310,starter:scary@320")
    check("a PG channel takes no TV-14 show", built.shelf["starter:tots"] = "empty")

    input.choices = [{ id: "starter:scary", state: "shelf", numberOverride: 110, optInConfirmed: false }]
    check("the viewer's number holds", onText(PlannerFirstLineup(input)) = "starter:scary@110,starter:west@310")
    input.choices = [{ id: "starter:scary", state: "shelf", numberOverride: 310, optInConfirmed: false }]
    built = PlannerFirstLineup(input)
    check("a taken default is not shared", onText(built) = "starter:scary@310" and built.shelf["starter:west"] = "noNumber")
    input.choices = [{ id: "starter:scary", state: "shelf", numberOverride: 20, optInConfirmed: false }]
    check("a grown-up channel never takes a Kids number", onText(PlannerFirstLineup(input)) = "starter:west@310,starter:scary@320")
    check("a kid channel may move anywhere", PlannerOverrideFits(tots, 150, catalog))
    check("and within 1 to 33", PlannerOverrideFits(tots, 33, catalog))
    check("nothing grown-up below 100", not PlannerOverrideFits(west, 99, catalog))

    input.snapshot = snapshotOf(library())
    built = PlannerFirstLineup(input)
    check("an empty library chooses nothing", built.on.count() = 0 and built.shelf.count() = 0)
end sub

function onText(built as object) as string
    out = []
    for each channel in built.on
        out.push(channel.id + "@" + channel.number.toStr())
    end for
    return out.join(",")
end function

sub main()
    m.total = 0
    m.failed = 0
    choiceTests()
    seasonAndCeilingTests()
    roomTests()
    lineupTests()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
