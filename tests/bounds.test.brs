' Headless tests of catalog 32's bands, kid status, ceilings and floors (engine catch-up slice 3): Recipe.bs (RecipeNew and
' RecipeBand*), KidStatus.bs, ChannelBounds.bs and the explicitOnly policy. The kid status cases follow KidStatusTest.kt and
' the floor table BandFloorsTest.kt's, over this file's own small catalog; the rest are the port's own. The grown-up leftovers
' fallback stays with KidStatus.bs's tests.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub is(name as string, actual as dynamic, expected as dynamic)
    if expected = invalid
        check(name, actual = invalid)
        return
    end if
    ok = actual <> invalid
    if ok
        ok = actual = expected
    end if
    check(name, ok)
    if not ok
        print "  got: "; actual
    end if
end sub

function value(label as string, result as object) as dynamic
    if not result.ok
        check(label + " builds: " + result.reason, false)
        return invalid
    end if
    return result.value
end function

function recipeIn(key as string, band as string, number as integer, maxRating as dynamic) as object
    return { key: key, name: "N", personality: "P", band: band, number: number, optIn: false, sources: [{ kind: "genre", name: "drama" }], exclusions: [], maxRating: maxRating, ordering: invalid, collectionHints: [] }
end function

function theCatalog() as object
    kid = value("kid recipe", RecipeNew(recipeIn("tots", "kids", 10, "PG")))
    family = value("family recipe", RecipeNew(recipeIn("fam", "family", 40, "PG")))
    teen = value("teen recipe", RecipeNew(recipeIn("teen", "teen", 70, "TV-14")))
    western = value("western recipe", RecipeNew(recipeIn("western", "genre", 310, invalid)))
    once = value("now family recipe", RecipeNew(recipeIn("once-upon", "family", 41, "PG")))
    late = value("after hours recipe", RecipeNew(recipeIn("after-hours", "premium", 504, invalid)))
    return {
        recipes: [kid, family, teen, western, once, late],
        leftovers: [{ key: "a", number: 66, maxRating: "PG" }, { key: "b", number: 99, maxRating: "TV-14" }, { key: "c", number: 199, maxRating: invalid }],
        everKidSafeKeys: ["tots", "once-upon", "lights-out"],
        kidsKeysNowFamily: ["once-upon"]
    }
end function

function rulesWith(maxRating as dynamic, adult as boolean) as object
    extras = []
    if adult
        extras.push({ name: "stationbreakAdult", value: true })
    end if
    return { maxRating: maxRating, extras: extras }
end function

function chan(id as string, number as dynamic, source as object) as object
    return { id: id, defaultNumber: number, numberOverride: invalid, state: "on", source: source }
end function

function starter(key as string, number as dynamic) as object
    return chan("starter:" + key, number, { kind: "starter", recipeKey: key, edited: false, rules: rulesWith(invalid, false) })
end function

function custom(number as dynamic, maxRating as dynamic, adult as boolean) as object
    return chan("custom:x", number, { kind: "custom", rules: rulesWith(maxRating, adult) })
end function

function leftovers(key as string, number as integer, maxRating as dynamic) as object
    return chan("leftovers:" + key, number, { kind: "leftovers", recipeKey: key, maxRating: maxRating })
end function

function retired(key as string, number as integer, maxRating as dynamic) as object
    return chan("starter:" + key, number, { kind: "custom", rules: rulesWith(maxRating, false) })
end function

sub bandTests()
    is("kids end", RecipeBandNumbers("kids").last, 33)
    is("family", RecipeBandNumbers("family").first, 34)
    is("teen end", RecipeBandNumbers("teen").last, 99)
    is("seasonal", RecipeBandNumbers("seasonal").last, 999)
    is("general is unchanged", RecipeBandNumbers("general").first, 100)
    is("band of 33", RecipeBandOf(33), "kids")
    is("band of 34", RecipeBandOf(34), "family")
    is("band of 67", RecipeBandOf(67), "teen")
    is("no band at 700", RecipeBandOf(700), invalid)
    is("a family recipe needs a ceiling", RecipeNew(recipeIn("f", "family", 40, invalid)).reason, "A young-band recipe has a rating ceiling, any other has none")
    is("a grown-up recipe has none", RecipeNew(recipeIn("g", "genre", 340, "PG")).reason, "A young-band recipe has a rating ceiling, any other has none")
    is("family is PG at most", RecipeNew(recipeIn("f", "family", 40, "TV-14")).reason, "The ceiling is above the band's limit")
    is("teen takes TV-14", RecipeNew(recipeIn("t", "teen", 67, "TV-14")).ok, true)
    is("teen not R", RecipeNew(recipeIn("t", "teen", 67, "R")).reason, "The ceiling is above the band's limit")
    is("the number is in the band", RecipeNew(recipeIn("k", "kids", 34, "PG")).reason, "The number is outside the band")
    snow = recipeIn("snow", "seasonal", 900, invalid)
    is("a seasonal recipe has a season", RecipeNew(snow).reason, "A seasonal recipe has a season")
    snow.season = "summer"
    is("a known one", RecipeNew(snow).reason, "A recipe field is missing or of the wrong type: season")
    snow.season = "christmas"
    is("and keeps it", RecipeNew(snow).value.season, "christmas")
end sub

sub kidStatusTests(catalog as object)
    is("a kid recipe", KidStatusPolicyOfRecipe(catalog.recipes[0], catalog), "kidsOnly")
    is("another is grown-up", KidStatusPolicyOfRecipe(catalog.recipes[3], catalog), "grownUp")
    is("an ever-kid key now family", KidStatusPolicyOfRecipe(catalog.recipes[4], catalog), "grownUp")
    is("After Hours", KidStatusPolicyOfRecipe(catalog.recipes[5], catalog), "explicitOnly")
    is("not a recipe", KidStatusPolicyOfRecipe(invalid, catalog), "kidsOnly")
    is("a kid starter", KidStatusBasePolicyOf(starter("tots", 10), catalog), "kidsOnly")
    is("a kid starter moved up", KidStatusBasePolicyOf(starter("tots", 150), catalog), "kidsOnly")
    is("a grown-up starter", KidStatusBasePolicyOf(starter("western", 310), catalog), "grownUp")
    is("any channel in 1 to 33", KidStatusBasePolicyOf(custom(20, invalid, false), catalog), "kidsOnly")
    is("a family number is not kid", KidStatusBasePolicyOf(custom(50, invalid, false), catalog), "custom")
    is("a custom channel", KidStatusBasePolicyOf(custom(150, invalid, false), catalog), "custom")
    is("a retired kid recipe stays kid", KidStatusBasePolicyOf(retired("lights-out", 150, invalid), catalog), "kidsOnly")
    is("kids leftovers", KidStatusBasePolicyOf(leftovers("a", 33, "PG"), catalog), "kidsOnly")
    is("grown-up leftovers", KidStatusBasePolicyOf(leftovers("c", 199, invalid), catalog), "grownUp")
    is("After Hours at 504", KidStatusBasePolicyOf(starter("after-hours", 504), catalog), "explicitOnly")
    is("After Hours with no number", KidStatusBasePolicyOf(starter("after-hours", invalid), catalog), "explicitOnly")
    is("After Hours below 100", KidStatusBasePolicyOf(starter("after-hours", 99), catalog), "grownUp")
    is("unreadable", KidStatusBasePolicyOf({}, catalog), "kidsOnly")
    noFamily = { everKidSafeKeys: catalog.everKidSafeKeys }
    is("no now-family list keeps them kid", KidStatusPolicyOfRecipe(catalog.recipes[4], noFamily), "kidsOnly")
    is("no key list", KidStatusPolicyOfRecipe(catalog.recipes[3], {}), "kidsOnly")
end sub

sub ceilingTests(catalog as object)
    is("a kid starter takes the recipe's", ChannelCeilingOf(starter("tots", 10), catalog), "PG")
    edited = starter("teen", 70)
    edited.source.edited = true
    edited.source.rules.maxRating = "G"
    is("an edited starter keeps its own", ChannelCeilingOf(edited, catalog), "G")
    is("a custom channel keeps its own", ChannelCeilingOf(custom(50, "R", false), catalog), "R")
    is("none stays none", ChannelCeilingOf(custom(50, invalid, false), catalog), invalid)
    is("1 to 33 is PG at most", ChannelCeilingOf(custom(20, "R", false), catalog), "PG")
    is("and G stays", ChannelCeilingOf(custom(20, "G", false), catalog), "G")
    is("an ever-kid key is PG at most", ChannelCeilingOf(starter("once-upon", 150), catalog), "PG")
    is("a built-in in the family band", ChannelCeilingOf(starter("western", 40), catalog), "PG")
    is("in the teen band", ChannelCeilingOf(starter("western", 70), catalog), "TV-14")
    is("above 99", ChannelCeilingOf(starter("western", 310), catalog), invalid)
    is("a retired one counts as built-in", ChannelCeilingOf(retired("gone", 40, "R"), catalog), "PG")
    is("catalog leftovers", ChannelCeilingOf(leftovers("b", 99, "R"), catalog), "TV-14")
    is("retired leftovers keep the stored one", ChannelCeilingOf(leftovers("old", 199, "PG-13"), catalog), "PG-13")
    is("unreadable", ChannelCeilingOf({}, catalog), "PG")
    ' The catalog governs where no band or kid cap could give the same answer: above 99, with a stored ceiling that differs.
    moved = starter("teen", 310)
    moved.source.rules.maxRating = "R"
    is("an unedited starter takes the recipe's, not the stored one", ChannelCeilingOf(moved, catalog), "TV-14")
    moved.source.rules.maxRating = invalid
    is("nor a stored none", ChannelCeilingOf(moved, catalog), "TV-14")
    moved.source.edited = true
    is("an edited one keeps the stored none", ChannelCeilingOf(moved, catalog), invalid)
    is("leftovers take the catalog's", ChannelCeilingOf(leftovers("b", 199, "R"), catalog), "TV-14")
    is("its none included", ChannelCeilingOf(leftovers("c", 199, "PG"), catalog), invalid)
    bare = chan("leftovers:gone", 40, { kind: "custom", rules: rulesWith("R", false) })
    is("a retired leftovers ID is built-in", ChannelCeilingOf(bare, catalog), "PG")
    bare.id = "starter:"
    is("so is a bare prefix", ChannelCeilingOf(bare, catalog), "PG")
    read = RulesReadText(("{'formatVersion':1,'seed':'0','sources':[{'type':'genre','name':'drama'}],'maxRating':'PG','stationbreakAdult':true,'timing':{'broadcastDay':{'utcOffsetMinutes':0}}}").replace("'", Chr(34)))
    fromText = custom(600, "PG", false)
    fromText.source.rules = read.rules
    is("the mark as the rules reader keeps it", ChannelFloorBand(fromText, catalog), "general")
    is("a kid channel with no stored ceiling", ChannelCeilingOf(custom(20, invalid, false), catalog), "PG")
    broken = custom(150, "R", false)
    broken.source.delete("rules")
    is("unreadable rules", ChannelCeilingOf(broken, catalog), "PG")
    part = custom(20, "R", false)
    part.defaultNumber = 20.5#
    is("a number that is not whole is a kid one", KidStatusIsKidChannel(part, catalog), true)
    marked = custom(600, "PG", false)
    marked.source.rules.extras.push({ name: "stationbreakAdult", value: "true" })
    is("only a boolean marks adult", ChannelFloorBand(marked, catalog), "family")
    young = { key: "o", name: "N", personality: "P", number: 99, maxRating: "TV-14" }
    is("teen leftovers", LeftoversRecipeNew(young).ok, true)
    young.maxRating = invalid
    is("a young one needs a ceiling", LeftoversRecipeNew(young).reason, "A young band's leftovers need a ceiling within the band's limit")
    young.number = 340
    is("not in a genre band", LeftoversRecipeNew(young).reason, "The number is outside the Kids, Family, Teen and General bands")
    young.number = 199
    young.maxRating = "PG"
    is("general has none", LeftoversRecipeNew(young).reason, "Grown-up leftovers have no rating ceiling")
end sub

sub floorTests(catalog as object)
    table = [
        ["a kid key", starter("tots", 5), "kids"],
        ["a custom at 12", custom(12, invalid, false), "kids"],
        ["no ceiling", custom(600, invalid, false), "general"],
        ["PG", custom(600, "PG", false), "family"],
        ["G", custom(600, "G", false), "family"],
        ["PG-13", custom(600, "PG-13", false), "teen"],
        ["TV-14", custom(600, "TV-14", false), "teen"],
        ["R", custom(600, "R", false), "general"],
        ["an adult copy", custom(600, "PG", true), "general"],
        ["an adult copy in 1 to 33", custom(12, "PG", true), "general"],
        ["After Hours", starter("after-hours", 504), "general"],
        ["a family starter", starter("fam", 40), "family"],
        ["a teen starter", starter("teen", 70), "teen"],
        ["a grown-up starter", starter("western", 310), "general"],
        ["a family starter with no number", starter("fam", invalid), "family"],
        ["leftovers 66", leftovers("a", 66, invalid), "family"],
        ["leftovers 99", leftovers("b", 99, invalid), "teen"],
        ["leftovers 199", leftovers("c", 199, invalid), "general"],
        ["a retired recipe's", retired("gone", 40, invalid), "family"]
    ]
    for each row in table
        is("floor of " + row[0], ChannelFloorBand(row[1], catalog), row[2])
    end for
    is("an unreadable channel is a kid one", ChannelFloorBand({}, catalog), "kids")
    moved = leftovers("a", 199, invalid)
    is("leftovers take the catalog number's band, not their own", ChannelFloorBand(moved, catalog), "family")
    is("the floor number", ChannelFloorOf(starter("teen", 70), catalog), 67)
end sub

' RetiredKidHoldTest.kt and BandCapTest.kt: a retired recipe's channel is stored as custom and stays held by its ID's key and its number.
sub retiredHoldTests(catalog as object)
    for each number in [20, 44, 72, 150]
        channel = retired("lights-out", number, "PG")
        is("a retired kid channel at " + number.toStr() + " is kid", KidStatusIsKidChannel(channel, catalog), true)
        is("and kids-only at " + number.toStr(), KidStatusBasePolicyOf(channel, catalog), "kidsOnly")
    end for
    odds = chan("leftovers:lights-out", 150, { kind: "custom", rules: rulesWith(invalid, false) })
    is("a kid-keyed leftovers ID is kid when stored as custom", KidStatusBasePolicyOf(odds, catalog), "kidsOnly")
    for each number in [150, 640]
        for each stored in [invalid, "R", "TV-MA"]
            is("a former kid key now family keeps PG at " + number.toStr(), ChannelCeilingOf(retired("once-upon", number, stored), catalog), "PG")
        end for
    end for
    viewer = custom(150, "R", false)
    for each channel in [retired("western", 150, "R"), viewer]
        is("a grown-up key and a viewer's channel keep their ceiling", ChannelCeilingOf(channel, catalog), "R")
    end for
    is("a retired grown-up recipe stays custom", KidStatusBasePolicyOf(retired("western", 150, invalid), catalog), "custom")
    is("the key of a retired channel is read from its ID", KidStatusRecipeKeyOf(retired("lights-out", 150, invalid)), "lights-out")
    is("and of retired leftovers", KidStatusRecipeKeyOf(chan("leftovers:odds", 150, { kind: "custom", rules: rulesWith(invalid, false) })), "odds")
    is("a viewer's channel has none", KidStatusRecipeKeyOf(viewer), invalid)
    for each prefix in ["starter:old-grown-up", "leftovers:old-odds"]
        old = chan(prefix, 50, { kind: "custom", rules: rulesWith(invalid, false) })
        is(prefix + " in the family band", ChannelCeilingOf(old, catalog), "PG")
        old.source.rules = rulesWith("R", false)
        is(prefix + " above the family cap", ChannelCeilingOf(old, catalog), "PG")
        old.defaultNumber = 80
        old.source.rules = rulesWith(invalid, false)
        is(prefix + " in the teen band", ChannelCeilingOf(old, catalog), "TV-14")
        old.source.rules = rulesWith("G", false)
        is(prefix + " below the cap", ChannelCeilingOf(old, catalog), "G")
        old.defaultNumber = 150
        old.source.rules = rulesWith(invalid, false)
        is(prefix + " outside the bands", ChannelCeilingOf(old, catalog), invalid)
    end for
    is("a viewer's own channel has no hidden cap", ChannelCeilingOf(custom(50, invalid, false), catalog), invalid)
end sub

' After Hours takes every explicit title as matched, and drops the kids tier.
sub explicitOnlyTests()
    library = "000000000000000000000000000000a0"
    id1 = "00000000000000000000000000000001"
    id2 = "00000000000000000000000000000002"
    id3 = "00000000000000000000000000000003"
    snapshot = TestSnapshotOf([
        { id: id1, kind: "movie", libraryId: library, officialRating: "XXX", genres: [], tags: [], studios: [] },
        { id: id2, kind: "movie", libraryId: library, officialRating: "R", genres: ["Drama"], tags: [], studios: [] },
        { id: id3, kind: "movie", libraryId: library, officialRating: "G", genres: ["Drama", "Children"], tags: [], studios: [] }
    ], [], [])
    rules = RulesReadText(("{'formatVersion':1,'seed':'0','sources':[{'type':'genre','name':'drama'}],'timing':{'broadcastDay':{'utcOffsetMinutes':0}}}").replace("'", Chr(34))).rules
    explicit = PoolEvaluateUnder(rules, snapshot, "explicitOnly").value
    ids = []
    for each entry in explicit.items
        ids.push(entry.id)
    end for
    is("explicit-only takes the explicit title and its own sources", ids.join(","), id1 + "," + id2)
    is("and drops the kids tier", explicit.counts.madeForKidsOut, 1)
    excluding = RulesReadText(("{'formatVersion':1,'seed':'0','sources':[{'type':'genre','name':'drama'}],'exclusions':[{'type':'genre','name':'romance'}],'timing':{'broadcastDay':{'utcOffsetMinutes':0}}}").replace("'", Chr(34))).rules
    romance = TestSnapshotOf([{ id: id1, kind: "movie", libraryId: library, officialRating: "XXX", genres: ["Romance"], tags: [], studios: [] }], [], [])
    is("an exclusion still drops an explicit title", PoolEvaluateUnder(excluding, romance, "explicitOnly").value.items.count(), 0)
    capped = RulesReadText(("{'formatVersion':1,'seed':'0','sources':[{'type':'genre','name':'drama'}],'maxRating':'PG','timing':{'broadcastDay':{'utcOffsetMinutes':0}}}").replace("'", Chr(34))).rules
    is("a ceiling still applies", PoolEvaluateUnder(capped, snapshot, "explicitOnly").value.items.count(), 0)
    is("grown-up does not take the explicit one", PoolEvaluateUnder(rules, snapshot, "grownUp").value.items.count(), 1)
    is("leftovers refuses the policy", LeftoversPool(snapshot, {}, invalid, "explicitOnly").ok, false)
    episodes = TestSnapshotOf([{ id: id1, kind: "episode", libraryId: library, seriesId: id2, genres: [], tags: [], studios: [] }], [{ id: id2, officialRating: "XXX", genres: [], tags: [], studios: [] }], [])
    is("an episode of an explicit series counts as matched", PoolEvaluateUnder(rules, episodes, "explicitOnly").value.items.count(), 1)
    is("a wrong case is still refused", PoolEvaluateUnder(rules, snapshot, "ExplicitOnly").ok, false)
end sub

sub main()
    m.total = 0
    m.failed = 0
    catalog = theCatalog()
    bandTests()
    kidStatusTests(catalog)
    ceilingTests(catalog)
    floorTests(catalog)
    retiredHoldTests(catalog)
    explicitOnlyTests()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
