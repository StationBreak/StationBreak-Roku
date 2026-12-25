' Headless test for the starter catalog (issue #7, slice 3): StarterCatalog.bs and its generated data CatalogData.bs.
'
' Ported one to one, same names and same inputs and expected values, from the reference's StarterCatalogTest.kt, CatalogV3Test.kt and
' CatalogManifestTest.kt (and Vega's starterCatalog.test.ts, catalogV3.test.ts and catalogManifest.test.ts, which port the same
' tests), with the reference's test support: CatalogManifest.kt (the manifest types, the fingerprint and manifestProblems), the frozen
' manifests CatalogManifestV1/V2/V3.kt, catalog 2 (CatalogV2Recipes.kt) and TestCatalog.kt. All of those are read from the
' reference's Kotlin at test time (scripts/gen-catalog.js, generateCatalogTests; the Kotlin is never copied or edited) except the
' fingerprint and manifestProblems, which are ported below.
'
' THE KEY CHECK: the fingerprint of every recipe of the Roku catalog is the frozen fingerprint of CatalogManifestV3, and every recipe of
' catalog 2 (built here from the reference's data) is that of CatalogManifestV2. A fingerprint is FNV-1a 64 over the UTF-8 bytes of a
' canonical text of what the recipe airs (CatalogManifest.kt, fingerprintOf), so one changed field, one reordered source or one
' changed matcher is a different hash.
'
' FINISHED WITH THE RECIPE RESOLVER (issue #7, slice 5; they waited on it in slice 3):
'   - StarterCatalogTest.everyRecipeResolvesWithinTheRulesListLimits: the exclusion-count half, and RecipeResolver.resolve over every recipe
'     against an empty library (the Kotlin `resolve` throws where its rules break a limit; here the result must be ok).
'   - CatalogV3Test.everyKidRecipeStaysKidSafe: everything it had, and assertAnchorsPassTheKidHold, which resolves each kid recipe against a
'     synthetic library with the RecipeResolver and LibraryNames, then evaluates the pool under KidStatus.policyOf (the recipe's policy).
' Already ported with the leaves (tests/lineupleaves.test.brs): StarterCatalogTest's aRecipeNeedsAValidKeyANumberInItsBandAndAPortableSource,
' aRecipeIsKidSafeExactlyWhenItHasACeiling, aKidRecipeCeilingIsOnTheLadderAndNoHigherThanPg, lineupDefaultsAreTheDecidedValues,
' aNonPortableExclusionIsRejected and leftoversAreStrictAboutNumberAndCeiling.
' Each test is a `sub` named for it and is called from main() after begin(group, name), which counts it; scripts/test-runner.js asserts the
' number of tests of each group. The tests after those are this port's own (marked "port:"). Test data is synthetic.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub begin(group as string, name as string)
    m.name = name
    m.tests[group] = m.tests[group] + 1
end sub

sub isTrue(label as string, value as boolean)
    check(m.name + ": " + label, value)
end sub

sub isFalse(label as string, value as boolean)
    check(m.name + ": " + label, not value)
end sub

sub eqInt(label as string, actual as dynamic, expected as integer)
    ok = false
    if (type(actual) = "Integer" or type(actual) = "roInt" or type(actual) = "roInteger") or (type(actual) = "Integer" or type(actual) = "roInt" or type(actual) = "roInteger")
        ok = actual = expected
    end if
    check(m.name + ": " + label, ok)
end sub

sub eqStr(label as string, actual as dynamic, expected as string)
    ok = false
    if (type(actual) = "String" or type(actual) = "roString") or (type(actual) = "String" or type(actual) = "roString")
        ok = RulesStrEq(actual, expected)
    end if
    check(m.name + ": " + label, ok)
end sub

sub isNone(label as string, actual as dynamic)
    check(m.name + ": " + label, actual = invalid)
end sub

' The same text lists in the same order.
sub eqList(label as string, actual as dynamic, expected as object)
    ok = false
    if type(actual) = "roArray"
        if actual.count() = expected.count()
            ok = true
            for i = 0 to expected.count() - 1
                if not RulesStrEq(actual[i], expected[i])
                    ok = false
                end if
            end for
        end if
    end if
    check(m.name + ": " + label, ok)
end sub

' The same members of two lists of text, in any order (Kotlin's Set equality).
sub eqSet(label as string, actual as dynamic, expected as object)
    ok = false
    if type(actual) = "roArray"
        ok = setsEqual(actual, expected)
    end if
    check(m.name + ": " + label, ok)
end sub

function setsEqual(a as object, b as object) as boolean
    for each x in a
        if not RulesNameIn(x, b)
            return false
        end if
    end for
    for each y in b
        if not RulesNameIn(y, a)
            return false
        end if
    end for
    return true
end function

' --- helpers --------------------------------------------------------------------------------------------------------------------

' The value of a constructor that must have worked, or an empty object (the check fails).
function built(label as string, result as object) as object
    check(m.name + ": " + label + " builds", result.ok)
    if not result.ok
        print "     reason: " + result.reason
        return {}
    end if
    return result.value
end function

function srcGenre(name as string) as object
    return { kind: "genre", name: name, extras: [] }
end function

function srcTag(name as string) as object
    return { kind: "tag", name: name, extras: [] }
end function

function srcLibrary() as object
    return { kind: "library", id: string(32, "0"), extras: [] }
end function

function srcYears(first as integer, last as integer) as object
    return { kind: "yearRange", from: first, to: last, extras: [] }
end function

' "kind:text" of a source, for comparing sources (Kotlin's data-class equality).
function sourceKeyOf(source as object) as string
    kind = source.kind
    if RulesStrEq(kind, "yearRange")
        return kind + ":" + RulesNumberOf(source.from) + ":" + RulesNumberOf(source.to)
    end if
    if RulesNameIn(kind, ["genre", "tag", "studio"])
        return kind + ":" + source.name
    end if
    return kind + ":" + source.id
end function

function sourceKeysOf(sources as object) as object
    out = []
    for each source in sources
        out.push(sourceKeyOf(source))
    end for
    return out
end function

' The names of the sources of `kind`.
function namesOfKind(sources as object, kind as string) as object
    out = []
    for each source in sources
        if RulesStrEq(source.kind, kind)
            out.push(source.name)
        end if
    end for
    return out
end function

function keysOf(list as object) as object
    out = []
    for each entry in list
        out.push(entry.key)
    end for
    return out
end function

function recipeOfKey(list as object, key as string) as object
    for each recipe in list
        if RulesStrEq(recipe.key, key)
            return recipe
        end if
    end for
    check(m.name + ": there is a recipe " + key, false)
    return {}
end function

' The shipped catalog, built once by the first StarterCatalog() call (main()).
function shipped() as object
    return m.catalog.value
end function

function v3Recipes() as object
    return m.catalog.value.recipes
end function

function v2Recipes() as object
    return m.v2
end function

function ratingEq(a as dynamic, b as dynamic) as boolean
    if a = invalid and b = invalid
        return true
    end if
    if a = invalid or b = invalid
        return false
    end if
    return RulesStrEq(a, b)
end function

' --- the reference's TestCatalog and recipeOf ---------------------------------------------------------------------------------

' TestCatalog.kt: a catalog view for tests. The planner always selects by identity since reference 0a38283f (the ranked paths are gone), so a
' catalog view no longer says whether it does.
function testCatalogNew(recipes as object, version as integer, leftovers as object, retiredNumbers as object, retiredKeys as object) as object
    return RulesFieldOk({ version: version, recipes: recipes, leftovers: leftovers, retiredNumbers: retiredNumbers, retiredKeys: retiredKeys })
end function

' A catalog of `recipes` at `version`, with the shipped leftovers and nothing retired.
function catalogOf(recipes as object, version as integer) as object
    return built("the test catalog", testCatalogNew(recipes, version, shipped().leftovers, [], []))
end function

function catalogWith(recipes as object, version as integer, leftovers as object, retiredKeys as object, retiredNumbers as object) as object
    return built("the test catalog", testCatalogNew(recipes, version, leftovers, retiredNumbers, retiredKeys))
end function

' recipeOf(key, number, hints, sources): the genre `key` as its one source unless `sources` is given; a kids recipe gets a G ceiling.
function recipeOf(key as string, number as integer, hints as object, sources as dynamic) as object
    band = "general"
    for each name in RecipeBands()
        if LineupInRange(RecipeBandNumbers(name), number)
            band = name
        end if
    end for
    list = [srcGenre(key)]
    if type(sources) = "roArray"
        list = sources
    end if
    ceiling = invalid
    if RulesStrEq(band, "kids")
        ceiling = "G"
    end if
    return built("recipe " + key, RecipeNew({
        key: key,
        name: "Channel " + key,
        personality: "Synthetic.",
        band: band,
        number: number,
        optIn: false,
        sources: list,
        exclusions: [],
        maxRating: ceiling,
        ordering: invalid,
        collectionHints: hints
    }))
end function

' Kotlin's `copy`: the recipe with `changes` (field name to value), through RecipeNew again (a data class runs its `init` on a copy).
function recipeCopy(recipe as object, changes as object) as object
    input = {}
    for each field in ["key", "name", "personality", "band", "number", "optIn", "sources", "exclusions", "maxRating", "ordering", "collectionHints", "filters", "theme", "qualifyingBar"]
        input[field] = recipe.lookup(field)
    end for
    for each field in changes.keys()
        input[field] = changes[field]
    end for
    return built("the copy", RecipeNew(input))
end function

' The same for a leftovers recipe.
function leftoversCopy(recipe as object, changes as object) as object
    input = { key: recipe.key, name: recipe.name, personality: recipe.personality, number: recipe.number, maxRating: recipe.maxRating }
    for each field in changes.keys()
        input[field] = changes[field]
    end for
    return built("the leftovers copy", LeftoversRecipeNew(input))
end function

' A canonical ID made of n in hex, zero padded (idOf of the reference's Snapshots.kt).
function idOf(n as integer) as string
    digits = "0123456789abcdef"
    text = ""
    rest = n
    while rest > 0
        text = mid(digits, (rest mod 16) + 1, 1) + text
        rest = rest \ 16
    end while
    return string(32 - len(text), "0") + text
end function

' --- catalog 2 (CatalogV2Recipes.kt): v2RecipesOf is in tests/catalog.helpers.brs, which the resolver tests share -------------------

' --- CatalogManifest.kt: the fingerprint ------------------------------------------------------------------------------------------

' The fingerprint is built as UTF-8 bytes directly (no long string is appended to or indexed with mid(), which is O(i)): `state` is
' { bytes, bad }. `bad` is set by what the Kotlin refuses with a `require` (a source with extras) or cannot write here (a free-form
' extras list on the filters); a recipe like that has no fingerprint.
function fpState() as object
    return { bytes: [], bad: false }
end function

' ASCII text, as it is.
sub fpRaw(state as object, ascii as string)
    for i = 1 to len(ascii)
        state.bytes.push(asc(mid(ascii, i, 1)))
    end for
end sub

' text(value): the UTF-8 byte length, ":", then the text.
sub fpText(state as object, value as string)
    body = Utf8Bytes(value)
    fpRaw(state, RulesNumberOf(body.count()) + ":")
    for each b in body
        state.bytes.push(b)
    end for
end sub

' A nullable whole number: "null" or its digits (Kotlin's append(Int?)).
sub fpNumber(state as object, value as dynamic)
    if value = invalid
        fpRaw(state, "null")
    else
        fpRaw(state, RulesNumberOf(value))
    end if
end sub

sub fpSource(state as object, source as object)
    if source.extras.count() > 0
        state.bad = true
        return
    end if
    kind = source.kind
    if RulesNameIn(kind, ["genre", "tag", "studio"])
        fpRaw(state, kind)
        fpText(state, source.name)
    else if RulesStrEq(kind, "yearRange")
        fpRaw(state, "years(" + RulesNumberOf(source.from) + "," + RulesNumberOf(source.to) + ")")
    else
        fpRaw(state, kind + "(" + source.id + ")")
    end if
    fpRaw(state, ";")
end sub

' The extras of a filters part: always an empty JSON object here, "{}"; a catalog's filters carry none.
sub fpExtras(state as object, extras as object)
    if extras.count() > 0
        state.bad = true
    end if
    fpRaw(state, "{}")
end sub

sub fpFilters(state as object, filters as object)
    lists = [["g", filters.genres], ["t", filters.tags], ["s", filters.studios], ["n", filters.notGenres]]
    for each pair in lists
        fpRaw(state, pair[0] + "[")
        names = pair[1]
        if type(names) = "roArray"
            for each name in names
                fpText(state, name)
            end for
            fpRaw(state, "]")
        else
            fpRaw(state, "-]")
        end if
    end for
    fpRaw(state, "years")
    fpNumber(state, filters.yearFrom)
    fpRaw(state, ":")
    fpNumber(state, filters.yearTo)
    fpRaw(state, "run")
    fpNumber(state, filters.minRuntimeMinutes)
    fpRaw(state, ":")
    fpNumber(state, filters.maxRuntimeMinutes)
    fpRaw(state, "ep")
    fpNumber(state, filters.episodeMinRuntimeMinutes)
    fpRaw(state, ":")
    fpNumber(state, filters.episodeMaxRuntimeMinutes)
    fpRaw(state, "mv")
    fpNumber(state, filters.movieMinRuntimeMinutes)
    fpRaw(state, ":")
    fpNumber(state, filters.movieMaxRuntimeMinutes)
    fpRaw(state, "kind")
    if filters.kind = invalid
        fpRaw(state, "-")
    else
        fpText(state, filters.kind)
    end if
    fpRaw(state, "extras")
    fpExtras(state, filters.extras)
    fpRaw(state, "yearsExtras")
    fpExtras(state, filters.yearsExtras)
    fpRaw(state, "runtimeExtras")
    fpExtras(state, filters.runtimeExtras)
    fpRaw(state, "episodeRuntimeExtras")
    fpExtras(state, filters.episodeRuntimeExtras)
    fpRaw(state, "movieRuntimeExtras")
    fpExtras(state, filters.movieRuntimeExtras)
end sub

sub fpMatcher(state as object, matcher as object)
    fpRaw(state, matcher.kind)
    fpText(state, matcher.folded)
end sub

sub fpTheme(state as object, theme as object)
    fpRaw(state, "anchors[")
    for each anchor in theme.anchors
        fpRaw(state, anchor.kind)
        fpMatcher(state, anchor.match)
    end for
    fpRaw(state, "]studios[")
    for each studio in theme.themeStudios
        fpMatcher(state, studio)
    end for
    fpRaw(state, "]format")
    if theme.format = invalid
        fpRaw(state, "-")
    else if RulesStrEq(theme.format, "films")
        fpRaw(state, "films")
    else
        fpRaw(state, "short-series")
    end if
    fpRaw(state, "anime")
    if theme.animeOnly
        fpRaw(state, "true")
    else
        fpRaw(state, "false")
    end if
    ' Catalog 17 and 19: only a recipe that asks for them writes them, so every other keeps its fingerprint.
    if theme.adultSignalOnGenreEntry
        fpRaw(state, "adultsignal")
    end if
    if theme.keepOutTitles.count() > 0
        fpRaw(state, "keepout[")
        for each matcher in theme.keepOutTitles
            fpMatcher(state, matcher)
        end for
        fpRaw(state, "]")
    end if
end sub

' The fingerprint of what `recipe` airs: 16 lower-case hex digits of FNV-1a 64 over the canonical text (CatalogManifest.kt,
' fingerprintOf), or invalid when the recipe has none (a source or filters part with extras). Remembered on the recipe in `fingerprintMemo`
' (a test-only key: the recipe is not changed otherwise), because the manifest checks fingerprint the whole catalog many times.
function fingerprintOf(recipe as object) as dynamic
    memo = recipe.lookup("fingerprintMemo")
    if (type(memo) = "String" or type(memo) = "roString") or (type(memo) = "String" or type(memo) = "roString")
        return memo
    end if
    state = fpState()
    fpRaw(state, "sources[")
    for each source in recipe.sources
        fpSource(state, source)
    end for
    fpRaw(state, "]exclusions[")
    for each source in recipe.exclusions
        fpSource(state, source)
    end for
    fpRaw(state, "]hints[")
    for each hint in recipe.collectionHints
        fpText(state, hint)
    end for
    fpRaw(state, "]ordering[")
    if recipe.ordering = invalid
        fpRaw(state, "-")
    else
        fpText(state, recipe.ordering)
    end if
    fpRaw(state, "]")
    if type(recipe.filters) = "roAssociativeArray"
        fpRaw(state, "filters[")
        fpFilters(state, recipe.filters)
        fpRaw(state, "]")
    end if
    if type(recipe.theme) = "roAssociativeArray"
        fpRaw(state, "theme[")
        fpTheme(state, recipe.theme)
        fpRaw(state, "]")
    end if
    ' Catalog 5: only a lower bar is written, so a recipe at the standard one keeps its earlier fingerprint. The values are in it, so
    ' changing what the lower bar means needs a newer catalog (CurationDefaults.MIN_USABLE_MS_NICHE = 21,600,000 ms, MIN_TITLES_NICHE = 4).
    if recipe.qualifyingBar <> invalid and recipe.qualifyingBar <> "standard"
        fpRaw(state, "bar[" + RulesNumberOf(LineupMinAirableRuntimeMsOf(recipe.qualifyingBar)) + ",4]")
    end if
    ' Catalog 12: only a seasonal recipe writes its season and window.
    season = recipe.lookup("season")
    if season <> invalid
        if season = "christmas"
            window = LineupDefaultChristmasSeason()
            name = "Christmas"
        else
            window = LineupDefaultHalloweenSeason()
            name = "Halloween"
        end if
        fpRaw(state, "season[" + name + "," + window.startMonth.toStr() + "/" + window.startDay.toStr() + "-" + window.endMonth.toStr() + "/" + window.endDay.toStr() + "]")
    end if
    if state.bad
        return invalid
    end if
    hex = U64ToHex(Fnv1a64(state.bytes))
    recipe.fingerprintMemo = hex
    return hex
end function

' --- CatalogManifest.kt: manifests and their check -------------------------------------------------------------------------------

function manifestRecipeOf(recipe as object) as object
    return { number: recipe.number, band: recipe.band, optIn: recipe.optIn, maxRating: recipe.maxRating, fingerprint: fingerprintOf(recipe) }
end function

function manifestRecipeEquals(a as dynamic, b as dynamic) as boolean
    if a = invalid or b = invalid
        return type(a) = type(b)
    end if
    same = a.number = b.number and a.optIn = b.optIn
    same = same and RulesStrEq(a.band, b.band) and ratingEq(a.maxRating, b.maxRating)
    if a.fingerprint = invalid or b.fingerprint = invalid
        return same and type(a.fingerprint) = type(b.fingerprint)
    end if
    return same and RulesStrEq(a.fingerprint, b.fingerprint)
end function

function manifestLeftoversEquals(a as dynamic, b as dynamic) as boolean
    if a = invalid or b = invalid
        return type(a) = type(b)
    end if
    return a.number = b.number and ratingEq(a.maxRating, b.maxRating)
end function

' Code-unit order of two texts (Kotlin's String comparison): true when a sorts before b.
function textLess(a as string, b as string) as boolean
    size = len(a)
    if len(b) < size
        size = len(b)
    end if
    for i = 1 to size
        x = asc(mid(a, i, 1))
        y = asc(mid(b, i, 1))
        if x <> y
            return x < y
        end if
    end for
    return len(a) < len(b)
end function

' The texts, sorted (insertion sort: the lists are a handful long).
function sortedTexts(values as object) as object
    out = []
    for each value in values
        out.push(value)
        at = out.count() - 1
        while at > 0
            if textLess(out[at], out[at - 1])
                swapped = out[at - 1]
                out[at - 1] = out[at]
                out[at] = swapped
                at = at - 1
            else
                exit while
            end if
        end while
    end for
    return out
end function

function listText(values as object) as string
    text = "["
    for i = 0 to values.count() - 1
        if i > 0
            text = text + ", "
        end if
        text = text + values[i]
    end for
    return text + "]"
end function

function intIn(list as object, value as integer) as boolean
    for each entry in list
        if entry = value
            return true
        end if
    end for
    return false
end function

function retirementProblems(catalog as object, key as string, number as integer) as object
    if not RulesNameIn(key, catalog.retiredKeys)
        return [key + " left the catalog without being retired"]
    end if
    if not intIn(catalog.retiredNumbers, number)
        return [key + " was retired but its number " + RulesNumberOf(number) + " was not"]
    end if
    return []
end function

' By key as an associative array: a recipe key is a-z, 0-9 and "-" (RecipeNew refuses any other), so the case folding of a key
' cannot merge two.
function byKeyOf(list as object) as object
    out = {}
    for each entry in list
        out[entry.key] = entry
    end for
    return out
end function

' The numbers catalogs 8, 12 and 13 moved by the owner's pre-release waiver (NUMBERS_WAIVED_AT_*), and whether this move is one.
function waivedNumbers() as object
    at8 = { "little-farm": 2, "sing-along-station": 4, "saturday-morning": 6, "backyard-fort": 8, "critter-channel": 10, "robot-factory": 12, "hey-science": 14, "pocket-heroes": 16, "flipbook": 18, "snowglobe": 20, "giggle-garage": 22, "wheels-and-whistles": 24, "small-sleuths": 26, "once-upon": 36, "rainy-day-matinee": 39, "little-spirits": 42, "spooky-sleepover": 45, "kids-odds-and-ends": 33 }
    at12 = { "always-december": 900, "jack-o-lantern-lounge": 910 }
    at13 = { "satire-desk": 190 }
    return [{ version: 8, moved: at8 }, { version: 12, moved: at12 }, { version: 13, moved: at13 }]
end function

function waived(catalog as object, manifest as object, key as string, number as integer) as boolean
    for each move in waivedNumbers()
        if manifest.version < move.version and catalog.version >= move.version
            target = move.moved.lookup(key)
            if target <> invalid
                if target = number
                    return true
                end if
            end if
        end if
    end for
    return false
end function

' The Kids band was 1 to 99 before catalog 8; an earlier manifest's "kids" number says which band it is in today.
function inTodaysBands(promise as object, version as integer) as object
    if version >= 8 or not RulesStrEq(promise.band, "kids")
        return promise
    end if
    out = {}
    out.append(promise)
    out.band = RecipeBandOf(promise.number)
    return out
end function

' What `catalog` breaks of `manifest`'s promises, as a list of messages (empty when it keeps them all). Ported from
' CatalogManifest.kt, manifestProblems: every shipped key is still in the catalog at the same number and band, or is retired with its
' number; a catalog that has not moved past the manifest's version has exactly the manifest's recipes and leftovers, with equal entries.
function manifestProblems(catalog as object, manifest as object) as object
    problems = []
    recipes = byKeyOf(catalog.recipes)
    leftovers = byKeyOf(catalog.leftovers)
    shipped = []
    for each promise in manifest.recipes
        shipped.push(inTodaysBands(promise, manifest.version))
    end for
    for each promise in shipped
        recipe = recipes.lookup(promise.key)
        if recipe = invalid
            for each problem in retirementProblems(catalog, promise.key, promise.number)
                problems.push(problem)
            end for
        else if (recipe.number <> promise.number or not RulesStrEq(recipe.band, promise.band)) and not waived(catalog, manifest, promise.key, recipe.number)
            problems.push(promise.key + " moved from " + RulesNumberOf(promise.number) + " (" + promise.band + ") to " + RulesNumberOf(recipe.number) + " (" + recipe.band + ")")
        end if
    end for
    for each promise in manifest.leftovers
        recipe = leftovers.lookup(promise.key)
        if recipe = invalid
            for each problem in retirementProblems(catalog, promise.key, promise.number)
                problems.push(problem)
            end for
        else if recipe.number <> promise.number and not waived(catalog, manifest, promise.key, recipe.number)
            problems.push("leftovers " + promise.key + " moved from " + RulesNumberOf(promise.number) + " to " + RulesNumberOf(recipe.number))
        end if
    end for
    if catalog.version <= manifest.version
        now = {}
        keys = []
        for each recipe in catalog.recipes
            now[recipe.key] = manifestRecipeOf(recipe)
            keys.push(recipe.key)
        end for
        promised = {}
        for each promise in shipped
            promised[promise.key] = { number: promise.number, band: promise.band, optIn: promise.optIn, maxRating: promise.maxRating, fingerprint: promise.fingerprint }
            if not RulesNameIn(promise.key, keys)
                keys.push(promise.key)
            end if
        end for
        changed = []
        for each key in keys
            if not manifestRecipeEquals(now.lookup(key), promised.lookup(key))
                changed.push(key)
            end if
        end for
        if changed.count() > 0
            problems.push("recipes changed without a new catalog version: " + listText(sortedTexts(changed)))
        end if
        nowLeftovers = {}
        leftoverKeys = []
        for each recipe in catalog.leftovers
            nowLeftovers[recipe.key] = { number: recipe.number, maxRating: recipe.maxRating }
            leftoverKeys.push(recipe.key)
        end for
        promisedLeftovers = {}
        for each promise in manifest.leftovers
            promisedLeftovers[promise.key] = { number: promise.number, maxRating: promise.maxRating }
            if not RulesNameIn(promise.key, leftoverKeys)
                leftoverKeys.push(promise.key)
            end if
        end for
        changedLeftovers = []
        for each key in leftoverKeys
            if not manifestLeftoversEquals(nowLeftovers.lookup(key), promisedLeftovers.lookup(key))
                changedLeftovers.push(key)
            end if
        end for
        if changedLeftovers.count() > 0
            problems.push("leftovers changed without a new catalog version: " + listText(sortedTexts(changedLeftovers)))
        end if
    end if
    return problems
end function

' The problems of `catalog` against the current manifest.
function problemsNow(catalog as object) as object
    return manifestProblems(catalog, m.manifests.peek())
end function

' The manifest recipe of `key`.
function manifestEntry(manifest as object, key as string) as object
    return recipeOfKey(manifest.recipes, key)
end function

' The keys of a manifest's recipes and leftovers with a ceiling.
function manifestKidKeys(manifest as object) as object
    out = []
    for each entry in manifest.recipes
        if entry.maxRating <> invalid
            out.push(entry.key)
        end if
    end for
    for each entry in manifest.leftovers
        if entry.maxRating <> invalid
            out.push(entry.key)
        end if
    end for
    return out
end function

' --- StarterCatalogTest -------------------------------------------------------------------------------------------------------

sub theCatalogHasSeventyToAHundredRecipes()
    size = v3Recipes().count()
    isTrue("size was " + RulesNumberOf(size), size >= 70 and size <= 110)
    eqInt("VERSION", StarterCatalogVersion(), 32)
    eqInt("version", shipped().version, 32)
    eqInt("the reference's version", RefCatalogVersion(), 32)
    eqInt("109 recipes", size, 109)
end sub

' The keys of the recipes and the leftovers, then the numbers.
function allKeys() as object
    out = keysOf(v3Recipes())
    for each key in keysOf(shipped().leftovers)
        out.push(key)
    end for
    return out
end function

function allNumbers() as object
    out = []
    for each recipe in v3Recipes()
        out.push(recipe.number)
    end for
    for each leftover in shipped().leftovers
        out.push(leftover.number)
    end for
    return out
end function

sub keysAndNumbersAreUniqueAcrossRecipesAndLeftovers()
    keys = allKeys()
    distinct = RecipeDistinct(keys)
    eqInt("keys", distinct.count(), keys.count())
    numbers = allNumbers()
    seen = {}
    for each number in numbers
        seen[RulesNumberOf(number)] = true
    end for
    eqInt("numbers", seen.count(), numbers.count())
end sub

sub noShippedKeyOrNumberIsRetired()
    for each key in allKeys()
        isFalse("key " + key + " is retired", RulesNameIn(key, shipped().retiredKeys))
    end for
    for each number in allNumbers()
        isFalse("number " + RulesNumberOf(number) + " is retired", intIn(shipped().retiredNumbers, number))
    end for
end sub

sub namesAreUniqueIgnoringCase()
    names = {}
    total = 0
    for each recipe in v3Recipes()
        names[lcase(recipe.name)] = true
        total = total + 1
    end for
    for each leftover in shipped().leftovers
        names[lcase(leftover.name)] = true
        total = total + 1
    end for
    eqInt("names", names.count(), total)
end sub

sub everyNameAndPersonalityIsWritten()
    for each entry in allWritten()
        isFalse(entry.key + " has a name", KotlinIsBlank(entry.name))
        isFalse(entry.key + " has a personality", KotlinIsBlank(entry.personality))
    end for
end sub

' The recipes and the leftovers, for a test of what both carry.
function allWritten() as object
    out = []
    for each recipe in v3Recipes()
        out.push(recipe)
    end for
    for each leftover in shipped().leftovers
        out.push(leftover)
    end for
    return out
end function

sub everyBandKeepsAtLeastHalfItsNumbersFree()
    numbers = allNumbers()
    for each band in RecipeBands()
        range = RecipeBandNumbers(band)
        size = range.last - range.first + 1
        used = 0
        for each number in numbers
            if LineupInRange(range, number)
                used = used + 1
            end if
        end for
        isTrue(band + " uses " + RulesNumberOf(used) + " of " + RulesNumberOf(size), used * 2 <= size)
    end for
end sub

sub everyBandHasRecipes()
    for each band in RecipeBands()
        found = false
        for each recipe in v3Recipes()
            if RulesStrEq(recipe.band, band)
                found = true
            end if
        end for
        isTrue(band + " is not empty", found)
    end for
end sub

sub kidRecipesCarryACeilingNoHigherThanPg()
    pg = RatingRank("PG")
    isTrue("PG is on the ladder", pg >= 0)
    kids = 0
    for each recipe in v3Recipes()
        if RulesStrEq(recipe.band, "kids")
            kids = kids + 1
            isTrue(recipe.key + " is kid-safe", recipe.kidSafe)
            rank = RatingRank(recipe.maxRating)
            isTrue(recipe.key + " has a valid ceiling", rank >= 0)
            isTrue(recipe.key + " ceiling is no higher than PG", rank <= pg)
        end if
    end for
    isTrue("there are kids recipes", kids > 0)
end sub

sub grownUpRecipesCarryNoCeiling()
    for each recipe in v3Recipes()
        if RecipeBandCeilingLimit(recipe.band) = invalid
            isFalse(recipe.key + " is not kid-safe", recipe.kidSafe)
            isNone(recipe.key + " has no ceiling", recipe.maxRating)
        end if
    end for
end sub

' The young bands (#1002): Kids 1 to 33 and Family 34 to 66 are capped at PG, Teen 67 to 99 at TV-14.
sub theYoungBandsAreAgeOrderedAndCapped()
    for each recipe in v3Recipes()
        if RulesStrEq(recipe.band, "family") and not recipe.kidSafe
            eqStr(recipe.key + " ceiling", recipe.maxRating, "PG")
        else if RulesStrEq(recipe.band, "teen") and not recipe.kidSafe
            eqStr(recipe.key + " ceiling", recipe.maxRating, "TV-14")
        end if
    end for
    numbers = []
    ratings = []
    leftovers = []
    leftovers.append(shipped().leftovers)
    leftovers.sortBy("number")
    for each leftover in leftovers
        numbers.push(leftover.number)
        ratings.push(leftover.maxRating)
    end for
    eqInt("leftovers", numbers.count(), 4)
    isTrue("leftovers numbers", numbers[0] = 33 and numbers[1] = 66 and numbers[2] = 99 and numbers[3] = 199)
    isTrue("leftovers ceilings", ratingEq(ratings[0], "PG") and ratingEq(ratings[1], "PG") and ratingEq(ratings[2], "TV-14") and ratings[3] = invalid)
    newFamily = []
    for each recipe in v3Recipes()
        if RulesStrEq(recipe.band, "family") and not RulesNameIn(recipe.key, shipped().everKidSafeKeys)
            newFamily.push(recipe.key)
        end if
    end for
    eqSet("the family recipes that were never kid ones", newFamily, ["big-screen-toons", "popcorn-matinee", "ink-and-paint", "starship-sunday", "prime-time-pals", "fireside"])
end sub

' Each exclusion list is within RulesLimits.MAX_LIST_ENTRIES, and every recipe resolves against an empty library: building the rules
' checks the limits again, collection hints included (the Kotlin `resolve` throws where it fails).
sub everyRecipeResolvesWithinTheRulesListLimits()
    limit = RulesLimits().maxListEntries
    for each recipe in v3Recipes()
        isTrue(recipe.key + " exclusions", recipe.exclusions.count() <= limit)
        isTrue(recipe.key + " sources", recipe.sources.count() <= limit)
        resolved = RecipeResolverResolve(recipe, idOf(&h5E), 0, m.noNames, m.noLibrary)
        if not resolved.ok
            print "     " + recipe.key + ": " + resolved.reason
        end if
        isTrue(recipe.key + " resolves", resolved.ok)
    end for
end sub

sub afterHoursIsTheOnlyOptInRecipe()
    optIn = []
    for each recipe in v3Recipes()
        if recipe.optIn
            optIn.push(recipe.key)
        end if
    end for
    eqList("the opt-in keys", optIn, ["after-hours"])
    eqStr("its band", recipeOfKey(v3Recipes(), "after-hours").band, "premium")
end sub

sub theLeftoversChannelsAreWhereTheyShouldBe()
    leftovers = shipped().leftovers
    eqInt("4 leftovers", leftovers.count(), 4)
    kids = recipeOfKey(leftovers, "kids-odds-and-ends")
    grownUps = recipeOfKey(leftovers, "odds-and-ends")
    eqInt("kids number", kids.number, 33)
    eqStr("kids ceiling", kids.maxRating, "PG")
    eqInt("grown-ups number", grownUps.number, 199)
    isNone("grown-ups ceiling", grownUps.maxRating)
end sub

sub noNameContainsARealNetworkName()
    denyList = ["ABC", "NBC", "CBS", "FOX", "HBO", "BBC", "Disney", "Nickelodeon", "Cartoon Network", "Cinemax", "Showtime", "Starz", "PBS", "AMC", "TCM", "Syfy", "MTV", "Discovery", "Treehouse"]
    for each entry in allWritten()
        folded = lcase(entry.name)
        for each bad in denyList
            isFalse(entry.name + " contains " + bad, instr(1, folded, lcase(bad)) > 0)
        end for
    end for
end sub

sub everySourceIsPortableAndEveryKeyIsAValidRecipeKey()
    for each recipe in v3Recipes()
        isTrue(recipe.key + " is a valid key", IsRecipeKey(recipe.key))
        isTrue(recipe.key + " has a source", recipe.sources.count() > 0)
        for each list in [recipe.sources, recipe.exclusions]
            for each source in list
                isTrue(recipe.key + " source " + source.kind + " is portable", RulesNameIn(source.kind, ["genre", "tag", "yearRange", "studio"]))
            end for
        end for
    end for
    for each leftover in shipped().leftovers
        isTrue(leftover.key + " is a valid key", IsRecipeKey(leftover.key))
    end for
end sub

sub recipeLooksUpByKey()
    found = StarterCatalogRecipe(shipped(), "after-hours")
    eqStr("after-hours", found.key, "after-hours")
    isNone("no-such-recipe", StarterCatalogRecipe(shipped(), "no-such-recipe"))
end sub

' The planner selects by identity (reference 0a38283f: the only path), over themed recipes: every recipe of the shipped catalog is themed.
sub theShippedCatalogIsThemedThroughout()
    view = shipped()
    for each recipe in view.recipes
        isTrue(recipe.key + " is themed", type(recipe.theme) = "roAssociativeArray")
    end for
    isFalse("a catalog view no longer carries the flag", view.doesExist("selectsByIdentity"))
end sub

sub theCatalogIsAStarterCatalogView()
    view = StarterCatalog().value
    isTrue("the same recipes", view.recipes.count() = v3Recipes().count())
    isTrue("the same leftovers", view.leftovers.count() = shipped().leftovers.count())
    isTrue("a view has a version", (type(view.version) = "Integer" or type(view.version) = "roInt" or type(view.version) = "roInteger"))
    isTrue("a view has retired numbers", type(view.retiredNumbers) = "roArray")
    isTrue("a view has retired keys", type(view.retiredKeys) = "roArray")
end sub

sub noRecipeListsTwoSourcesThatDifferOnlyByCase()
    for each recipe in v3Recipes()
        for each kind in ["genre", "tag"]
            names = []
            for each list in [recipe.sources, recipe.exclusions]
                for each name in namesOfKind(list, kind)
                    names.push(name)
                end for
            end for
            folded = {}
            for each name in names
                folded[lcase(name)] = true
            end for
            eqInt(recipe.key + " has no case-only duplicates among its " + kind + "s", folded.count(), names.count())
        end for
    end for
end sub

' --- CatalogV3Test ------------------------------------------------------------------------------------------------------------

' Not TMDB genres (CatalogV3Test): anime everywhere, and the spellings each catalog allows per recipe (EXEMPT_AT_6, 7 and 8).
' Hand-copied from the reference's test, so a PORT-OWN regression test of which recipe may carry which genre.
function scraperGenres() as object
    return ["Anime"]
end function

function exemptGenres(key as string) as object
    pairs = [
        ["little-farm", "Preschool"], ["little-farm", "Pre-school"],
        ["starport", "Sci-Fi"], ["one-season-only", "Mini-Series"], ["life-stories", "Biography"], ["game-night", "Game Show"],
        ["couch-talk", "Talk Show"], ["sideline", "Sport"], ["open-road", "Travel"], ["simmer", "Food"], ["fixer-hour", "Home and Garden"],
        ["curtain-call", "Musical"], ["noir-nights", "Film-Noir"], ["kung-fu-theater", "Martial Arts"],
        ["starship-sunday", "Sci-Fi"], ["popcorn-epic", "Sci-Fi"], ["short-stack", "Short"], ["festival-circuit", "Indie"]
    ]
    out = []
    for each pair in pairs
        if RulesStrEq(pair[0], key)
            out.push(pair[1])
        end if
    end for
    return out
end function

sub everyGenreIsATmdbGenreOrAKnownScraperSpelling()
    for each recipe in v3Recipes()
        names = []
        if not recipe.optIn
            names = namesOfKind(recipe.sources, "genre")
        end if
        if type(recipe.filters) = "roAssociativeArray"
            if type(recipe.filters.genres) = "roArray"
                for each name in recipe.filters.genres
                    names.push(name)
                end for
            end if
        end if
        for each name in names
            isTrue(recipe.key + " has genre " + name, TmdbIsGenre(name) or RulesNameIn(name, scraperGenres()) or RulesNameIn(name, exemptGenres(recipe.key)))
        end for
    end for
end sub

sub theOptInRecipesKeepEveryCatalogTwoSource()
    count = 0
    for each old in v2Recipes()
        if old.optIn
            count = count + 1
            fresh = recipeOfKey(v3Recipes(), old.key)
            isTrue(old.key + " is still opt-in", fresh.optIn)
            newSources = sourceKeysOf(fresh.sources)
            for each key in sourceKeysOf(old.sources)
                isTrue(old.key + " keeps " + key, RulesNameIn(key, newSources))
            end for
            oldExclusions = sourceKeysOf(old.exclusions)
            for each key in sourceKeysOf(fresh.exclusions)
                isTrue(old.key + " excludes no more than catalog 2: " + key, RulesNameIn(key, oldExclusions))
            end for
            ' No filter where catalog 2 had none (catalog 2 has no filters at all).
            isNone(old.key + " filters no more", fresh.filters)
        end if
    end for
    isTrue("an opt-in recipe exists", count > 0)
end sub

sub everyRecipeIsThemedAndCurated()
    for each recipe in v3Recipes()
        isTrue(recipe.key + " is themed", type(recipe.theme) = "roAssociativeArray")
        eqStr(recipe.key + " is curated", recipe.ordering, "curated")
        eqInt(recipe.key + " has no hints", recipe.collectionHints.count(), 0)
    end for
end sub

function animeOnlyKeys() as object
    return ["level-up", "little-spirits", "tokyo-after-school", "giant-robot-hour", "power-level", "cherry-blossom-hour"]
end function

sub theFourAnimeChannelsAreAnimeOnly()
    found = []
    for each recipe in v3Recipes()
        if recipe.theme.animeOnly
            found.push(recipe.key)
        end if
    end for
    eqSet("the anime-only keys", found, animeOnlyKeys())
end sub

sub noKidRecipeHasFamily()
    kids = []
    inFamilyBand = []
    for each recipe in v3Recipes()
        if RulesNameIn("genre:Family", sourceKeysOf(recipe.sources))
            if recipe.kidSafe
                kids.push(recipe.key)
            end if
            if RulesStrEq(recipe.band, "family")
                inFamilyBand.push(recipe.key)
            end if
        end if
    end for
    eqList("the kid recipes with Family", kids, [])
    eqList("the family band recipes with Family", inFamilyBand, ["rainy-day-matinee", "popcorn-matinee", "prime-time-pals"])
end sub

sub laughTrackIsComedyAloneAndComedyCountyIsGenreComedy()
    laugh = recipeOfKey(v3Recipes(), "laugh-track")
    eqList("the sitcom sources", sourceKeysOf(laugh.sources), ["genre:Comedy", "tag:sitcom", "tag:situation comedy"])
    ' Catalog 5 (#786) narrowed this from every TMDB genre but Comedy, Family and Romance (catalogGapsAreClosed...).
    notASitcom = ["Animation", "Documentary", "Reality", "News", "Talk", "Soap"]
    twists = recipeOfKey(v3Recipes(), "satire-desk").filters.genres
    eqSet("notGenres is what is not a sitcom, the shape genres and Comedy County's twists", laugh.filters.notGenres, joined(joined(notASitcom, ["Horror", "Thriller"]), twists))
    county = recipeOfKey(v3Recipes(), "satire-desk")
    eqStr("the name", county.name, "Oddly Funny")
    eqStr("the personality", county.personality, "Comedy with a twist of something else, in half-hour bites.")
    eqList("the sources", sourceKeysOf(county.sources), ["genre:Comedy"])
    eqList("the filter genres", county.filters.genres, ["Crime", "Action", "Mystery", "Fantasy", "Science Fiction", "Music", "Action & Adventure", "Sci-Fi & Fantasy"])
end sub

sub comedyCountyKeepsSatireDesksKeyAndNumber()
    county = recipeOfKey(v3Recipes(), "satire-desk")
    eqInt("number", county.number, 190)
    eqStr("band", county.band, "general")
end sub

sub theFormatPromisesAreWhereTheyShouldBe()
    matinee = recipeOfKey(v3Recipes(), "rainy-day-matinee")
    isNone("matinee format", matinee.theme.format)
    eqStr("matinee kind", matinee.filters.kind, "movie")
    for each key in ["laugh-track", "satire-desk"]
        recipe = recipeOfKey(v3Recipes(), key)
        eqStr(key + " format", recipe.theme.format, "shortSeries")
        eqStr(key + " kind", recipe.filters.kind, "episode")
        eqInt(key + " runtime", recipe.filters.maxRuntimeMinutes, 35)
        isTrue(key + " leaves out Animation", RulesNameIn("Animation", recipe.filters.notGenres))
    end for
    promised = []
    for each recipe in v3Recipes()
        if recipe.theme.format <> invalid
            promised.push(recipe.key)
        end if
    end for
    eqSet("the recipes with a promise", promised, ["laugh-track", "satire-desk"])
end sub

sub mustAlsoMatchFiltersAreWhereTheyShouldBe()
    kungFu = recipeOfKey(v3Recipes(), "kung-fu-theater").filters
    eqList("kung fu genres", kungFu.genres, ["Action", "Adventure", "Drama", "Fantasy", "History", "Martial Arts"])
    eqList("kung fu notGenres", kungFu.notGenres, ["Science Fiction", "Sci-Fi"])
    eqList("deep space", recipeOfKey(v3Recipes(), "deep-space-drift").filters.genres, ["Science Fiction", "Sci-Fi & Fantasy"])
    eqList("creature feature", recipeOfKey(v3Recipes(), "creature-feature").filters.genres, ["Horror", "Science Fiction", "Thriller"])
    eqList("cartoons after dark", recipeOfKey(v3Recipes(), "cartoons-after-dark").filters.genres, ["Animation"])
    eqList("rubber suit", recipeOfKey(v3Recipes(), "rubber-suit-theatre").filters.genres, ["Science Fiction", "Horror", "Action", "Adventure", "Fantasy", "Thriller", "Sci-Fi & Fantasy", "Action & Adventure"])
end sub

sub aV2CollectionHintBecomesAnExactCollectionAnchorUnlessAnAnchorCoversIt()
    dino = recipeOfKey(v3Recipes(), "critter-channel").theme.anchors
    eqInt("one anchor", dino.count(), 1)
    eqStr("a collection", dino[0].kind, "collection")
    eqStr("an exact matcher", dino[0].match.kind, "exact")
    eqStr("named Dinosaurs", dino[0].match.name, "Dinosaurs")
    ' Covered by a prototype anchor, so not added twice.
    westerns = recipeOfKey(v3Recipes(), "dusty-trails").theme.anchors
    eqInt("westerns", westerns.count(), 1)
end sub

sub noRecipeHasCollectionHints()
    for each recipe in v3Recipes()
        eqInt(recipe.key + " hints", recipe.collectionHints.count(), 0)
    end for
end sub

' What catalog 2 promised, as frozen in its manifest, and in catalog order.
sub keysNumbersBandsCeilingsAndOptInMatchCatalogTwo()
    kept = []
    for each recipe in v3Recipes()
        if not RulesNameIn(recipe.key, newSinceTwo())
            kept.push(recipe.key)
        end if
    end for
    stillThere = []
    for each key in keysOf(v2Recipes())
        if not RulesNameIn(key, shipped().retiredKeys)
            stillThere.push(key)
        end if
    end for
    eqSet("catalog 2's keys that are not retired", kept, stillThere)
    for each fresh in v3Recipes()
        if not RulesNameIn(fresh.key, newSinceTwo())
            old = manifestEntry(m.manifests[1], fresh.key)
            ' The waived renumberings of catalogs 8, 12 and 13; the Kids band of catalog 2 is the three young bands now.
            expectedNumber = old.number
            rebanded = RulesStrEq(old.band, "kids")
            waivedTo = waivedNumberOf(fresh.key)
            if waivedTo <> invalid
                expectedNumber = waivedTo
                if RulesNameIn(fresh.key, ["always-december", "jack-o-lantern-lounge", "satire-desk"])
                    rebanded = true
                end if
            end if
            eqInt(fresh.key + " number", fresh.number, expectedNumber)
            expectedBand = old.band
            if rebanded
                expectedBand = RecipeBandOf(fresh.number)
            end if
            eqStr(fresh.key + " band", fresh.band, expectedBand)
            isTrue(fresh.key + " ceiling", ratingEq(fresh.maxRating, ceilingSinceTwo(fresh.key, old.maxRating)))
            isTrue(fresh.key + " opt-in", fresh.optIn = old.optIn)
        end if
    end for
end sub

' CEILINGS_LOWERED_AT_6 and CEILINGS_CHANGED_AT_31: every other ceiling is catalog 2's.
function ceilingSinceTwo(key as string, old as dynamic) as dynamic
    if RulesStrEq(key, "small-sleuths") or RulesStrEq(key, "snowglobe")
        return "TV-Y7"
    end if
    return old
end function

function waivedNumberOf(key as string) as dynamic
    for each moved in waivedNumbers()
        target = moved.moved.lookup(key)
        if target <> invalid
            return target
        end if
    end for
    return invalid
end function

' The recipes added since catalog 2 (NEW_SINCE_2).
function newSinceTwo() as object
    return ["big-screen-toons", "popcorn-matinee", "starship-sunday", "prime-time-pals", "homeroom", "mask-and-mantle", "level-up", "popcorn-epic", "nervous-laughter", "couch-premiere", "banners-and-battlements", "ink-and-paint", "wrong-side", "smoke-filled-room", "short-stack", "out-and-about", "festival-circuit", "wild-hours", "fjord-and-fog", "fireside"]
end function

sub grownUpRecipesKeepTheKidsGenreExclusionsAndAnimeAndKidRecipesHaveNone()
    kidsGenres = []
    for each name in KidHoldGenres()
        kidsGenres.push("genre:" + name)
    end for
    for each recipe in v3Recipes()
        ' A young recipe of catalog 2, and Fireside (PLAIN_NEW_AT_31), is plain: no exclusions.
        if recipe.maxRating <> invalid and (not RulesNameIn(recipe.key, newSinceTwo()) or RulesStrEq(recipe.key, "fireside"))
            eqInt(recipe.key + " has no exclusions", recipe.exclusions.count(), 0)
        else
            have = sourceKeysOf(recipe.exclusions)
            letsOneIn = false
            for each key in kidsGenres
                if not RulesNameIn(key, have)
                    letsOneIn = true
                end if
            end for
            isFalse(recipe.key + " lets a kids' genre in", letsOneIn)
            excludesAnime = RulesNameIn("genre:Anime", have) and RulesNameIn("tag:anime", have)
            ' An opt-in recipe keeps catalog 2's exclusions exactly: its holdback never narrows.
            expected = not RulesNameIn(recipe.key, animeOnlyKeys()) and not recipe.optIn
            isTrue(recipe.key + " anime exclusions", excludesAnime = expected)
        end if
    end for
end sub

sub guestOnlyIsExactlyTheYearRangeRecipes()
    expected = ["flipbook", "rabbit-ears", "shag-carpet", "neon-decade", "dial-up", "flip-phone", "binge-row", "fresh-cut", "silver-screen"]
    found = []
    for each recipe in v3Recipes()
        if recipe.guestOnly
            found.push(recipe.key)
        end if
    end for
    eqSet("the guest-only keys", found, expected)
end sub

sub everyKidRecipeStaysKidSafe()
    count = 0
    for each fresh in v3Recipes()
        if fresh.kidSafe
            count = count + 1
            old = recipeOfKey(v2Recipes(), fresh.key)
            expectedCeiling = ceilingSinceTwo(fresh.key, old.maxRating)
            isTrue(fresh.key + " ceiling", ratingEq(fresh.maxRating, expectedCeiling))
            eqInt(fresh.key + " has no theme studios", fresh.theme.themeStudios.count(), 0)
            ' No kid recipe gains a genre source its live recipe did not have (but Little Farm at catalog 6, #591).
            oldGenres = namesOfKind(old.sources, "genre")
            if RulesStrEq(fresh.key, "little-farm")
                oldGenres.push("Preschool")
                oldGenres.push("Pre-school")
            end if
            for each name in namesOfKind(fresh.sources, "genre")
                isTrue(fresh.key + " gains genre " + name, RulesNameIn(name, oldGenres))
            end for
            assertAnchorsPassTheKidHold(fresh)
        end if
    end for
    isTrue("there are kid recipes, and each was checked", count > 0)
    kids = 0
    for each recipe in v3Recipes()
        if RulesStrEq(recipe.band, "kids")
            kids = kids + 1
        end if
    end for
    eqInt("every Kids recipe was checked", count, kids)
end sub

' A neutral library: for every collection or title anchor, a matching collection or title that holds three films. Only the anchors can
' reach them. The R film is above every kid ceiling, so it proves the ceiling still applies. The G drama is inside the ceiling but not
' made for kids, so it proves the made-for-kids gate still applies. The TV-Y film passes both, and being kept proves the anchor reaches
' the pool.
sub assertAnchorsPassTheKidHold(recipe as object)
    anchors = []
    for each anchor in recipe.theme.anchors
        if not RulesStrEq(anchor.kind, "studio")
            anchors.push(anchor)
        end if
    end for
    if anchors.count() = 0
        return
    end if
    items = []
    collections = []
    collectionEntries = []
    grownUp = []
    kids = []
    for i = 0 to anchors.count() - 1
        anchor = anchors[i]
        name = anchor.match.folded
        adult = { id: idOf(&h100 + 3 * i), kind: "movie", libraryId: idOf(&hA0), officialRating: "R", genres: ["Drama"] }
        plain = { id: idOf(&h102 + 3 * i), kind: "movie", libraryId: idOf(&hA0), officialRating: "G", genres: ["Drama"] }
        kid = { id: idOf(&h101 + 3 * i), kind: "movie", libraryId: idOf(&hA0), officialRating: "TV-Y", genres: ["Kids"] }
        grownUp.push(adult.id)
        grownUp.push(plain.id)
        kids.push(kid.id)
        if RulesStrEq(anchor.kind, "collection")
            id = idOf(&h1000 + i)
            collections.push({ id: id, movies: [adult.id, kid.id, plain.id], episodes: [], series: [], seasons: [] })
            collectionEntries.push({ id: id, name: name })
            items.push(adult)
            items.push(kid)
            items.push(plain)
        else
            adult.name = name
            kid.name = name
            plain.name = name
            items.push(adult)
            items.push(kid)
            items.push(plain)
        end if
    end for
    names = built("the collection names", CollectionNamesNew(collectionEntries))
    library = TestSnapshotOf(items, [], collections)
    resolved = RecipeResolverResolve(recipe, idOf(&h5E), 0, names, LibraryNamesNew(library, names))
    if not resolved.ok
        check(recipe.key + ": the anchors resolve: " + resolved.reason, false)
        return
    end if
    evaluated = PoolEvaluateUnder(resolved.value, library, KidStatusPolicyOfRecipe(recipe))
    if not evaluated.ok
        check(recipe.key + ": the pool evaluates: " + evaluated.reason, false)
        return
    end if
    kept = []
    for each entry in evaluated.value.items
        kept.push(entry.id)
    end for
    eqSet(recipe.key + ": the kid films are kept and the grown-up ones held out", kept, kids)
    held = true
    for each id in kept
        if RulesNameIn(id, grownUp)
            held = false
        end if
    end for
    isTrue(recipe.key + ": none of the grown-up films is kept", held)
end sub

function kindLetter(kind as string) as string
    if RulesStrEq(kind, "collection")
        return "C"
    end if
    if RulesStrEq(kind, "title")
        return "T"
    end if
    return "S"
end function

function matcherLetter(kind as string) as string
    if RulesStrEq(kind, "exact")
        return "E"
    end if
    if RulesStrEq(kind, "prefix")
        return "P"
    end if
    if RulesStrEq(kind, "contains")
        return "C"
    end if
    return "W"
end function

' The folded names, joined with a newline, hashed with FNV-1a 64 over their UTF-8 bytes (digestOf).
function digestOf(matchers as object) as string
    text = ""
    for i = 0 to matchers.count() - 1
        if i > 0
            text = text + chr(10)
        end if
        text = text + matchers[i].folded
    end for
    return U64ToHex(Fnv1a64(Utf8Bytes(text)))
end function

' Count, then a kind letter and a matcher letter for each anchor in order, then a digest of the folded names.
function anchorPin(recipe as object) as string
    anchors = recipe.theme.anchors
    shape = ""
    matchers = []
    for i = 0 to anchors.count() - 1
        if i > 0
            shape = shape + " "
        end if
        shape = shape + kindLetter(anchors[i].kind) + matcherLetter(anchors[i].match.kind)
        matchers.push(anchors[i].match)
    end for
    return RulesNumberOf(anchors.count()) + " " + shape + " " + digestOf(matchers)
end function

function studioPin(recipe as object) as string
    studios = recipe.theme.themeStudios
    letters = ""
    for i = 0 to studios.count() - 1
        if i > 0
            letters = letters + " "
        end if
        letters = letters + matcherLetter(studios[i].kind)
    end for
    return RulesNumberOf(studios.count()) + " " + letters + " " + digestOf(studios)
end function

sub theAnchorPortIsPinnedPerRecipe()
    pins = RefAnchorPins()
    eqInt("36 pins were read", pins.count(), 36)
    withAnchors = []
    for each recipe in v3Recipes()
        if recipe.theme.anchors.count() > 0
            withAnchors.push(recipe)
        end if
    end for
    eqInt("the recipes with anchors are the pinned ones", withAnchors.count(), pins.count())
    for each pin in pins
        recipe = recipeOfKey(withAnchors, pin.key)
        if recipe.count() > 0
            eqStr(pin.key + " pin", anchorPin(recipe), pin.pin)
        end if
    end for
end sub

sub theThemeStudiosArePinnedPerRecipe()
    pins = RefStudioPins()
    eqInt("12 pins were read", pins.count(), 12)
    themed = []
    for each recipe in v3Recipes()
        if recipe.theme.themeStudios.count() > 0
            themed.push(recipe)
        end if
    end for
    eqInt("the recipes with studios are the pinned ones", themed.count(), pins.count())
    for each pin in pins
        recipe = recipeOfKey(themed, pin.key)
        if recipe.count() > 0
            eqStr(pin.key + " pin", studioPin(recipe), pin.pin)
        end if
    end for
end sub

' --- CatalogManifestTest -------------------------------------------------------------------------------------------------------

sub theShippedCatalogKeepsEveryManifest()
    for each manifest in m.manifests
        problems = manifestProblems(shipped(), manifest)
        eqInt("manifest v" + RulesNumberOf(manifest.version) + " has no problem", problems.count(), 0)
        for each problem in problems
            print "     " + problem
        end for
    end for
    eqInt("32 manifests", m.manifests.count(), 32)
    for i = 0 to m.manifests.count() - 1
        eqInt("manifest " + RulesNumberOf(i + 1) + " is version " + RulesNumberOf(i + 1), m.manifests[i].version, i + 1)
    end for
    eqInt("the current version is frozen too", shipped().version, m.manifests.peek().version)
    eqInt("as many recipes as the last manifest", v3Recipes().count(), m.manifests.peek().recipes.count())
end sub

' Catalog 4 (the spread day end) changed no recipe and no leftovers: the bump only moves starters to format 5.
sub versionFourIsVersionThreeEntryForEntry()
    eqInt("manifest 4 is version 4", m.manifests[3].version, 4)
    eqInt("the same recipes", m.manifests[3].recipes.count(), m.manifests[2].recipes.count())
    for i = 0 to m.manifests[2].recipes.count() - 1
        a = m.manifests[2].recipes[i]
        b = m.manifests[3].recipes[i]
        isTrue("recipe " + a.key, RulesStrEq(a.key, b.key) and a.number = b.number and RulesStrEq(a.band, b.band) and a.optIn = b.optIn and ratingEq(a.maxRating, b.maxRating) and RulesStrEq(a.fingerprint, b.fingerprint))
    end for
    eqInt("the same leftovers", m.manifests[3].leftovers.count(), m.manifests[2].leftovers.count())
    for i = 0 to m.manifests[2].leftovers.count() - 1
        a = m.manifests[2].leftovers[i]
        b = m.manifests[3].leftovers[i]
        isTrue("leftovers " + a.key, RulesStrEq(a.key, b.key) and a.number = b.number and ratingEq(a.maxRating, b.maxRating))
    end for
end sub

' The catalog swap (spec 23) keeps every promise but what the recipes air: the same keys, numbers, bands, opt-in flags and ceilings,
' and the same leftovers, so no ceiling a channel is scheduled under moves at the swap.
sub versionThreeKeepsEveryKeyNumberBandAndCeiling()
    eqSet("the same keys", keysOf(m.manifests[1].recipes), keysOf(m.manifests[2].recipes))
    for each old in m.manifests[1].recipes
        fresh = manifestEntry(m.manifests[2], old.key)
        eqInt(old.key + " number", fresh.number, old.number)
        eqStr(old.key + " band", fresh.band, old.band)
        isTrue(old.key + " opt-in", fresh.optIn = old.optIn)
        isTrue(old.key + " ceiling", ratingEq(fresh.maxRating, old.maxRating))
        ' Every recipe is themed and programmed now, so each airs differently.
        isFalse(old.key + " airs differently", RulesStrEq(fresh.fingerprint, old.fingerprint))
    end for
    eqInt("the same leftovers", m.manifests[1].leftovers.count(), m.manifests[2].leftovers.count())
    for i = 0 to m.manifests[1].leftovers.count() - 1
        a = m.manifests[1].leftovers[i]
        b = m.manifests[2].leftovers[i]
        isTrue("leftovers " + a.key, RulesStrEq(a.key, b.key) and a.number = b.number and ratingEq(a.maxRating, b.maxRating))
    end for
    ' Catalog 2's recipes as kept in the code are still what manifest V2 froze.
    v2Leftovers = [
        built("kids leftovers", LeftoversRecipeNew({ key: "kids-odds-and-ends", name: "Kids' Odds & Ends", personality: "Synthetic.", number: 99, maxRating: "PG" })),
        built("leftovers", LeftoversRecipeNew({ key: "odds-and-ends", name: "Odds & Ends", personality: "Synthetic.", number: 199, maxRating: invalid }))
    ]
    v2 = catalogWith(v2Recipes(), 2, v2Leftovers, [], [])
    problems = manifestProblems(v2, m.manifests[1])
    eqInt("catalog 2 keeps manifest 2", problems.count(), 0)
    for each problem in problems
        print "     " + problem
    end for
end sub

sub versionTwoKeepsEveryVersionOneKeyNumberAndBand()
    for each old in m.manifests[0].recipes
        fresh = manifestEntry(m.manifests[1], old.key)
        eqInt(old.key + " number", fresh.number, old.number)
        eqStr(old.key + " band", fresh.band, old.band)
        isTrue(old.key + " opt-in", fresh.optIn = old.optIn)
        isTrue(old.key + " ceiling", ratingEq(fresh.maxRating, old.maxRating))
        ' Only the grown-up recipes changed what they air.
        isTrue(old.key + " changed only if grown-up", RulesStrEq(old.band, "kids") = RulesStrEq(old.fingerprint, fresh.fingerprint))
    end for
    eqInt("the same leftovers", m.manifests[0].leftovers.count(), m.manifests[1].leftovers.count())
end sub

' Catalog 2's promise (catalog 3's is in CatalogV3Test, with the anime exclusions added).
sub everyGrownUpRecipeExcludesTheKidsGenresAndKidRecipesKeepTheirSources()
    kidsGenres = []
    for each name in KidHoldGenres()
        kidsGenres.push("genre:" + name)
    end for
    for each recipe in v2Recipes()
        if recipe.maxRating <> invalid
            eqInt(recipe.key + " has no exclusions", recipe.exclusions.count(), 0)
        else
            eqList(recipe.key + " excludes the kids' genres", sourceKeysOf(recipe.exclusions), kidsGenres)
        end if
    end for
    ' A kid recipe of catalog 2 still fingerprints as it did at version 1, tags included.
    for each old in m.manifests[0].recipes
        if RulesStrEq(old.band, "kids")
            recipe = recipeOfKey(v2Recipes(), old.key)
            eqStr(old.key + " fingerprint", fingerprintOf(recipe), old.fingerprint)
        end if
    end for
    hasTag = false
    for each source in recipeOfKey(v2Recipes(), "little-farm").sources
        if RulesStrEq(source.kind, "tag")
            hasTag = true
        end if
    end for
    isTrue("little-farm has a tag", hasTag)
end sub

sub catalogSourcesCarryNoExtras()
    for each recipe in v3Recipes()
        for each list in [recipe.sources, recipe.exclusions]
            for each source in list
                eqInt(recipe.key + " " + source.kind + " extras", source.extras.count(), 0)
            end for
        end for
    end for
end sub

sub theKidsLeftoversKeyIsAlwaysShippedWithACeiling()
    kids = recipeOfKey(shipped().leftovers, "kids-odds-and-ends")
    isTrue("a ceiling", kids.maxRating <> invalid)
    isFalse("not retired", RulesNameIn("kids-odds-and-ends", shipped().retiredKeys))
    for each manifest in m.manifests
        found = false
        for each entry in manifest.leftovers
            if RulesStrEq(entry.key, "kids-odds-and-ends")
                found = true
                isTrue("manifest v" + RulesNumberOf(manifest.version) + " has a ceiling", entry.maxRating <> invalid)
            end if
        end for
        isTrue("manifest v" + RulesNumberOf(manifest.version) + " has it", found)
    end for
end sub

sub theFingerprintIsAFixedFunctionOfTheCanonicalText()
    ' Worked out independently of this code, so the JVM and linuxX64 must both give exactly these (and so must this port).
    sources = [srcGenre("Sci-Fi"), srcTag("caf" + chr(233)), srcYears(1980, 1989)]
    recipe = recipeOf("alpha", 110, ["Kaiju"], sources)
    eqStr("the first", fingerprintOf(recipe), RefWorkedFingerprint())
    shuffled = recipeCopy(recipe, { ordering: "shuffle" })
    eqStr("with shuffle", fingerprintOf(shuffled), RefWorkedFingerprintShuffle())
    eqStr("the first, as the reference's test writes it", RefWorkedFingerprint(), "a31d4dbdbabab50a")
end sub

' Any change to what a recipe airs must change its fingerprint.
sub whatARecipeAirsIsInTheFingerprint()
    plainFirst = v2Recipes()[0]
    base = fingerprintOf(plainFirst)
    reversed = []
    for i = plainFirst.sources.count() - 1 to 0 step -1
        reversed.push(plainFirst.sources[i])
    end for
    withExtra = []
    for each source in plainFirst.sources
        withExtra.push(source)
    end for
    withExtra.push(srcGenre("Extra"))
    hintsMore = []
    for each hint in plainFirst.collectionHints
        hintsMore.push(hint)
    end for
    hintsMore.push("More")
    changes = [
        { sources: withExtra },
        { sources: reversed },
        { exclusions: [srcTag("scary")] },
        { collectionHints: hintsMore },
        { ordering: "chronological" }
    ]
    for i = 0 to changes.count() - 1
        isFalse("change " + RulesNumberOf(i) + " changes the fingerprint", RulesStrEq(base, fingerprintOf(recipeCopy(plainFirst, changes[i]))))
    end for
    ' Length prefixes keep two texts from reading as one.
    isFalse("ab,c is not a,bc", RulesStrEq(fingerprintOf(recipeCopy(plainFirst, { collectionHints: ["ab", "c"] })), fingerprintOf(recipeCopy(plainFirst, { collectionHints: ["a", "bc"] }))))
    ' A themed recipe's theme and filters are in it too.
    first = v3Recipes()[0]
    themed = fingerprintOf(first)
    theme = first.theme
    anchor = built("the anchor", AnchorNew("collection", built("the matcher", MatcherExact("Box Set 1"))))
    anchors = []
    for each existing in theme.anchors
        anchors.push(existing)
    end for
    anchors.push(anchor)
    moreAnchors = built("the theme", ThemeNew(anchors, theme.themeStudios, theme.format, theme.animeOnly))
    flipped = built("the theme", ThemeNew(theme.anchors, theme.themeStudios, theme.format, not theme.animeOnly))
    isFalse("an anchor changes it", RulesStrEq(themed, fingerprintOf(recipeCopy(first, { theme: moreAnchors }))))
    isFalse("animeOnly changes it", RulesStrEq(themed, fingerprintOf(recipeCopy(first, { theme: flipped }))))
    isFalse("filters change it", RulesStrEq(themed, fingerprintOf(recipeCopy(first, { filters: moviesOnly() }))))
end sub

function moviesOnly() as object
    return built("the filters", CatalogFiltersOf({ kind: "movie" }))
end function

sub everKidSafeKeysHoldEveryKidSafeKeyOfTheCatalogAndEveryManifest()
    current = []
    for each recipe in v3Recipes()
        if recipe.kidSafe
            current.push(recipe.key)
        end if
    end for
    for each leftover in shipped().leftovers
        if LineupInRange(RecipeBandNumbers("kids"), leftover.number)
            current.push(leftover.key)
        end if
    end for
    isTrue("the catalog has kid-safe keys", current.count() > 0)
    ever = shipped().everKidSafeKeys
    for each key in current
        isTrue("the current catalog: " + key, RulesNameIn(key, ever))
    end for
    for each manifest in m.manifests
        for each key in manifestEverKidKeys(manifest)
            isTrue("manifest " + RulesNumberOf(manifest.version) + ": " + key, RulesNameIn(key, ever))
        end for
    end for
    isTrue("kids-odds-and-ends", RulesNameIn("kids-odds-and-ends", ever))
end sub

' From catalog 8 a ceiling no longer means kid-safe: Family and Teen channels have one too.
function manifestEverKidKeys(manifest as object) as object
    kept = []
    for each recipe in manifest.recipes
        if recipe.maxRating <> invalid and (manifest.version < 8 or RulesStrEq(recipe.band, "kids"))
            kept.push(recipe.key)
        end if
    end for
    for each leftover in manifest.leftovers
        if leftover.maxRating <> invalid and (manifest.version < 8 or LineupInRange(RecipeBandNumbers("kids"), leftover.number))
            kept.push(leftover.key)
        end if
    end for
    return kept
end function

sub theEverKidSafeKeysAreStillTheVersionOneSet()
    eqSet("the set", shipped().everKidSafeKeys, manifestKidKeys(m.manifests[0]))
end sub

sub aChangeToWhatARecipeAirsNeedsANewerVersion()
    recipes = v3Recipes()
    now = shipped().version
    first = recipes[0]
    anchor = built("the anchor", AnchorNew("collection", built("the matcher", MatcherExact("Box Set 1"))))
    anchors = []
    for each existing in first.theme.anchors
        anchors.push(existing)
    end for
    anchors.push(anchor)
    moreAnchors = built("the theme", ThemeNew(anchors, first.theme.themeStudios, first.theme.format, first.theme.animeOnly))
    withExtra = []
    for each source in first.sources
        withExtra.push(source)
    end for
    withExtra.push(srcGenre("Extra"))
    changed = [
        withFirst(recipeCopy(first, { sources: withExtra })),
        withFirst(recipeCopy(first, { theme: moreAnchors })),
        withFirst(recipeCopy(first, { filters: moviesOnly() })),
        withFirst(recipeCopy(first, { maxRating: "G" })),
        ' Lowering a grown-up recipe's bar to niche admits thinner channels: it needs a newer catalog (catalog 5's regression guard).
        withKey("punchline", recipeCopy(recipeOfKey(recipes, "punchline"), { qualifyingBar: "niche" })),
        withLast(recipeOf("brand-new", 598, [], invalid))
    ]
    for i = 0 to changed.count() - 1
        isTrue("change " + RulesNumberOf(i) + " is caught at this version", problemsNow(catalogOf(changed[i], now)).count() > 0)
        eqInt("change " + RulesNumberOf(i) + " is allowed at the next", problemsNow(catalogOf(changed[i], now + 1)).count(), 0)
    end for
    stricter = []
    for each leftover in shipped().leftovers
        if leftover.number = 33
            stricter.push(leftoversCopy(leftover, { maxRating: "G" }))
        else
            stricter.push(leftover)
        end if
    end for
    isTrue("a stricter leftovers is caught at this version", problemsNow(catalogWith(recipes, now, stricter, [], [])).count() > 0)
    eqInt("and allowed at the next", problemsNow(catalogWith(recipes, now + 1, stricter, [], [])).count(), 0)
end sub

' The items of `a` and then of `b`.
function joined(a as object, b as object) as object
    out = []
    for each item in a
        out.push(item)
    end for
    for each item in b
        out.push(item)
    end for
    return out
end function

' The shipped recipes with the first one replaced by `replacement`.
function withFirst(replacement as object) as object
    out = [replacement]
    for i = 1 to v3Recipes().count() - 1
        out.push(v3Recipes()[i])
    end for
    return out
end function

' The shipped recipes with the one of `key` replaced by `replacement`.
function withKey(key as string, replacement as object) as object
    out = []
    for each recipe in v3Recipes()
        if RulesStrEq(recipe.key, key)
            out.push(replacement)
        else
            out.push(recipe)
        end if
    end for
    return out
end function

' The shipped recipes and then `extra`.
function withLast(extra as object) as object
    out = []
    for each recipe in v3Recipes()
        out.push(recipe)
    end for
    out.push(extra)
    return out
end function

' Catalog 5 (#786) keeps every key, number, band, opt-in flag and ceiling and the leftovers; it changes what the recipes named below air or
' need: Cartoons After Dark, Laugh Track and the single lanes of a niche theme (a lower qualifying bar).
sub versionFiveChangesOnlyTheRecipesTheCatalogGapsNames()
    eqInt("manifest 5 is version 5", m.manifests[4].version, 5)
    eqSet("the same keys", keysOf(m.manifests[3].recipes), keysOf(m.manifests[4].recipes))
    eqInt("the same leftovers", m.manifests[4].leftovers.count(), m.manifests[3].leftovers.count())
    for i = 0 to m.manifests[3].leftovers.count() - 1
        a = m.manifests[3].leftovers[i]
        b = m.manifests[4].leftovers[i]
        isTrue("leftovers " + a.key, RulesStrEq(a.key, b.key) and a.number = b.number and ratingEq(a.maxRating, b.maxRating))
    end for
    ' Named here, not derived from the shipped data: lowering a recipe's bar changes its fingerprint, so a recipe that gained the niche bar
    ' without being named would be caught only if this list were independent of the catalog (the same nine as theNicheRecipes...).
    named = ["cartoons-after-dark", "laugh-track", "midnight-projector", "dusty-trails", "front-lines", "matinee-tears", "couch-talk", "glass-house", "backstage-pass", "tokyo-after-school"]
    changed = []
    for each old in m.manifests[3].recipes
        fresh = manifestEntry(m.manifests[4], old.key)
        eqInt(old.key + " number", fresh.number, old.number)
        eqStr(old.key + " band", fresh.band, old.band)
        isTrue(old.key + " opt-in", fresh.optIn = old.optIn)
        isTrue(old.key + " ceiling", ratingEq(fresh.maxRating, old.maxRating))
        if not RulesStrEq(old.fingerprint, fresh.fingerprint)
            changed.push(old.key)
        end if
    end for
    eqSet("only the named recipes air or need something else", changed, named)
end sub

' The bar joins the fingerprint only when it is not the standard one, so every earlier manifest still holds.
sub theQualifyingBarIsInTheFingerprintOnlyWhenItIsNotTheStandardOne()
    grownUp = v2Recipes()[40]
    standard = fingerprintOf(grownUp)
    eqStr("a standard bar is the earlier fingerprint", fingerprintOf(recipeCopy(grownUp, { qualifyingBar: "standard" })), standard)
    isFalse("a niche bar changes it", RulesStrEq(fingerprintOf(recipeCopy(grownUp, { qualifyingBar: "niche" })), standard))
end sub

' Catalog 5 (#786, the catalog gaps): the pieces of CatalogGapsTest.kt that read the catalog itself. The pool and planner cases of that
' file need the reference's curation, which the first choice here does not port yet.
sub catalogGapsAreClosed()
    cartoons = recipeOfKey(v3Recipes(), "cartoons-after-dark")
    isTrue("Cartoons After Dark takes the Animation genre", RulesNameIn("genre:Animation", sourceKeysOf(cartoons.sources)))
    eqList("and not Family", cartoons.filters.notGenres, ["Family"])
    eqList("its filter genre stays Animation", cartoons.filters.genres, ["Animation"])
    for each tag in ["tag:adult animation", "tag:animated sitcom"]
        isTrue("it keeps " + tag, RulesNameIn(tag, sourceKeysOf(cartoons.sources)))
    end for
    isTrue("it keeps its anchors", cartoons.theme.anchors.count() > 0)

    laugh = recipeOfKey(v3Recipes(), "laugh-track")
    excluded = laugh.filters.notGenres
    for each genre in ["Animation", "Documentary", "Reality", "News", "Talk"]
        isTrue("Laugh Track excludes " + genre, RulesNameIn(genre, excluded))
    end for
    twists = recipeOfKey(v3Recipes(), "satire-desk").filters.genres
    isTrue("Comedy County has twist genres", twists.count() > 0)
    for each twist in twists
        isTrue("Laugh Track leaves " + twist + " to Comedy County", RulesNameIn(twist, excluded))
    end for
    for each extra in ["Drama", "Adventure", "History", "War", "War & Politics", "Western", "Comedy", "Family", "Romance"]
        isFalse("Laugh Track takes a sitcom that is also " + extra, RulesNameIn(extra, excluded))
    end for
    isFalse("no Kids genre (every grown-up recipe excludes it)", RulesNameIn("Kids", excluded))
    isFalse("no TV Movie (it does nothing under kind = Episode)", RulesNameIn("TV Movie", excluded))
    eqInt("no genre twice", RecipeDistinct(excluded).count(), excluded.count())
end sub

sub theNicheRecipesHaveTheLowerBarAndNoOtherRecipeDoes()
    ' Membership is a judgement call recorded by name in the catalog: no rule derives it, so the set is pinned here.
    nicheKeys = ["midnight-projector", "dusty-trails", "front-lines", "matinee-tears", "couch-talk", "glass-house", "backstage-pass", "tokyo-after-school", "cartoons-after-dark", "short-stack"]
    niche = []
    for each recipe in v3Recipes()
        if recipe.qualifyingBar = "niche"
            niche.push(recipe.key)
            isFalse(recipe.key + " is not a kid recipe", recipe.kidSafe)
            isFalse(recipe.key + " is not opt-in", recipe.optIn)
        else
            eqStr(recipe.key + " keeps the standard bar", recipe.qualifyingBar, "standard")
        end if
    end for
    eqSet("the niche recipes", niche, nicheKeys)
end sub

sub theLowerBarIsSixHoursAndTheStandardIsTwelve()
    isTrue("the niche bar is lower than the standard one", LineupMinAirableRuntimeMsOf("niche") < LineupMinAirableRuntimeMs())
    isTrue("niche is 6 hours", LineupMinAirableRuntimeMsOf("niche") = 21600000#)
    isTrue("standard is 12 hours", LineupMinAirableRuntimeMsOf("standard") = 43200000#)
    isTrue("no bar is the standard one", LineupMinAirableRuntimeMsOf(invalid) = 43200000#)
    isTrue("an unknown bar is never a lower one", LineupMinAirableRuntimeMsOf("Niche") = 43200000#)
    isTrue("a bar that is not text is never a lower one", LineupMinAirableRuntimeMsOf(6) = 43200000#)
end sub

' Every bar RecipeNew accepts is handled by name: the hours (LineupMinAirableRuntimeMsOf) and the catalog's reading of a spec (CatalogBarOf) agree
' with the list, so a bar added to RecipeQualifyingBars() without them fails here instead of falling back to the standard bar in silence.
sub everyQualifyingBarIsHandledByName()
    hours = { standard: 43200000#, niche: 21600000# }
    eqInt("two bars", RecipeQualifyingBars().count(), 2)
    for each bar in RecipeQualifyingBars()
        isTrue(bar + " has hours here", hours.doesExist(bar))
        isTrue(bar + " has those hours", LineupMinAirableRuntimeMsOf(bar) = hours[bar])
        eqStr(bar + " is read from a spec", CatalogBarOf({ bar: bar }), bar)
        isTrue(bar + " is accepted by RecipeNew", RecipeNew({ key: "sample", name: "Sample", personality: "A sample.", band: "general", number: 150, optIn: false, sources: [srcGenre("Comedy")], exclusions: [], maxRating: invalid, ordering: invalid, collectionHints: [], qualifyingBar: bar }).ok)
    end for
    eqStr("a spec with no bar is standard", CatalogBarOf({}), "standard")
    eqStr("an unknown spec bar is standard", CatalogBarOf({ bar: "Niche" }), "standard")
end sub

sub aKidRecipeCannotCarryTheLowerBar()
    kids = recipeOfKey(v3Recipes(), "little-farm")
    made = RecipeNew({ key: kids.key, name: kids.name, personality: kids.personality, band: kids.band, number: kids.number, optIn: false, sources: kids.sources, exclusions: kids.exclusions, maxRating: kids.maxRating, ordering: "curated", collectionHints: [], qualifyingBar: "niche" })
    isFalse("a kid recipe with a niche bar is refused", made.ok)
    eqStr("with the Kotlin's message", made.reason, "A kid recipe has the standard qualifying bar")
    unknown = RecipeNew({ key: kids.key, name: kids.name, personality: kids.personality, band: kids.band, number: kids.number, optIn: false, sources: kids.sources, exclusions: kids.exclusions, maxRating: kids.maxRating, ordering: "curated", collectionHints: [], qualifyingBar: "Niche" })
    isFalse("an unknown bar is refused", unknown.ok)
end sub

' Catalog 6 (#591) keeps every key, number, band and opt-in flag and the leftovers. It changes what six kids recipes air and one kids ceiling (Small
' Sleuths, PG to TV-Y7); nothing else moves.
sub versionSixChangesOnlyTheKidsRecipesIssue591Names()
    eqInt("manifest 6 is version 6", m.manifests[5].version, 6)
    eqSet("the same keys", keysOf(m.manifests[4].recipes), keysOf(m.manifests[5].recipes))
    eqInt("the same leftovers", m.manifests[5].leftovers.count(), m.manifests[4].leftovers.count())
    for i = 0 to m.manifests[4].leftovers.count() - 1
        a = m.manifests[4].leftovers[i]
        b = m.manifests[5].leftovers[i]
        isTrue("leftovers " + a.key, RulesStrEq(a.key, b.key) and a.number = b.number and ratingEq(a.maxRating, b.maxRating))
    end for
    changed = []
    for each old in m.manifests[4].recipes
        fresh = manifestEntry(m.manifests[5], old.key)
        eqInt(old.key + " number", fresh.number, old.number)
        eqStr(old.key + " band", fresh.band, old.band)
        isTrue(old.key + " opt-in", fresh.optIn = old.optIn)
        if not RulesStrEq(old.key, "small-sleuths")
            isTrue(old.key + " ceiling", ratingEq(fresh.maxRating, old.maxRating))
        end if
        if not RulesStrEq(old.fingerprint, fresh.fingerprint)
            changed.push(old.key)
        end if
    end for
    eqStr("Small Sleuths held PG", manifestEntry(m.manifests[4], "small-sleuths").maxRating, "PG")
    eqStr("and holds TV-Y7", manifestEntry(m.manifests[5], "small-sleuths").maxRating, "TV-Y7")
    eqSet("only the six kids recipes of #591 air something else", changed, ["once-upon", "backyard-fort", "robot-factory", "giggle-garage", "little-spirits", "little-farm"])
end sub

' The new source lists, pinned (Saturday Morning is not in them: it stays the flagship). The lists are hand-copied from the reference's test: a PORT-OWN
' regression test of the generated data, which the manifest fingerprints (read from the Kotlin) already hold to the reference.
sub theKidsRecipesTightenedAtVersionSixHaveTheirNewSources()
    eqList("once-upon", sourceKeysOf(recipeOfKey(v3Recipes(), "once-upon").sources), ["tag:fairy tale", "tag:fairy-tale", "tag:folk tale"])
    eqList("backyard-fort", sourceKeysOf(recipeOfKey(v3Recipes(), "backyard-fort").sources), ["genre:Adventure", "genre:Action & Adventure", "tag:adventure"])
    eqList("robot-factory", sourceKeysOf(recipeOfKey(v3Recipes(), "robot-factory").sources), ["genre:Science Fiction", "genre:Sci-Fi & Fantasy", "tag:robots", "tag:space", "tag:sci-fi"])
    eqList("giggle-garage", sourceKeysOf(recipeOfKey(v3Recipes(), "giggle-garage").sources), ["genre:Comedy", "tag:silly", "tag:slapstick"])
    eqList("little-spirits", sourceKeysOf(recipeOfKey(v3Recipes(), "little-spirits").sources), ["tag:family anime"])
    eqList("little-farm", sourceKeysOf(recipeOfKey(v3Recipes(), "little-farm").sources), ["genre:Preschool", "genre:Pre-school", "tag:preschool", "tag:toddler"])
    eqStr("small-sleuths holds TV-Y7", recipeOfKey(v3Recipes(), "small-sleuths").maxRating, "TV-Y7")
    eqList("saturday-morning is unchanged", sourceKeysOf(recipeOfKey(v3Recipes(), "saturday-morning").sources), ["genre:Animation", "genre:Kids", "tag:cartoon", "tag:shorts", "tag:children"])
end sub

' Catalog 7 (the recipe pack: #994, #997 to #999, #1000) keeps every key, number, band, opt-in flag, ceiling and the leftovers, and changes no kids
' recipe. It changes the sources or filters of the recipes named here.
' (The 28 keys of the pack are hand-copied from the reference's PACK_AT_7: a PORT-OWN regression test; the frozen manifest V7 is what holds the fingerprints.)
sub versionSevenChangesOnlyTheRecipesThePackNames()
    eqInt("manifest 7 is version 7", m.manifests[6].version, 7)
    eqSet("the same keys", keysOf(m.manifests[5].recipes), keysOf(m.manifests[6].recipes))
    eqInt("the same leftovers", m.manifests[6].leftovers.count(), m.manifests[5].leftovers.count())
    for i = 0 to m.manifests[5].leftovers.count() - 1
        a = m.manifests[5].leftovers[i]
        b = m.manifests[6].leftovers[i]
        isTrue("leftovers " + a.key, RulesStrEq(a.key, b.key) and a.number = b.number and ratingEq(a.maxRating, b.maxRating))
    end for
    pack = ["punchline", "game-night", "couch-talk", "matinee-tears", "sideline", "open-road", "simmer", "fixer-hour", "curtain-call", "order-in-the-court", "silver-screen", "dead-drop", "kung-fu-theater", "docs-and-dusters", "front-lines", "noir-nights", "life-stories", "disaster-zone", "starport", "drive-in-double", "neon-rain", "end-times", "whodunit-isles", "continental-drift", "seoul-sundays", "masala-hour", "telenovela-tonight", "one-season-only"]
    changed = []
    for each old in m.manifests[5].recipes
        fresh = manifestEntry(m.manifests[6], old.key)
        eqInt(old.key + " number", fresh.number, old.number)
        eqStr(old.key + " band", fresh.band, old.band)
        isTrue(old.key + " opt-in", fresh.optIn = old.optIn)
        isTrue(old.key + " ceiling", ratingEq(fresh.maxRating, old.maxRating))
        if not RulesStrEq(old.fingerprint, fresh.fingerprint)
            changed.push(old.key)
            isFalse(old.key + " is not a kids recipe (no kids recipe changes at 7)", RulesStrEq(old.band, "kids"))
        end if
    end for
    eqSet("only the recipes the pack names", changed, pack)
end sub

' The spellings and sources the pack adds, pinned. Each old string stays where the issue said to keep it. Hand-copied from the reference's test: a
' PORT-OWN regression test of the generated data (the fingerprints of the frozen manifest V7 are what tie it to the reference).
sub thePackRecipesHaveTheirNewSources()
    r = v3Recipes()
    isTrue("punchline", packHas(r, "punchline", ["tag:stand-up", "tag:stand-up comedy"]))
    isTrue("life-stories", packHas(r, "life-stories", ["tag:based on a true story", "tag:based on true story", "genre:Biography"]))
    eqList("end-times", sourceKeysOf(recipeOfKey(r, "end-times").sources), ["tag:post-apocalyptic", "tag:post-apocalyptic future", "tag:apocalypse", "tag:wasteland"])
    eqList("disaster-zone", sourceKeysOf(recipeOfKey(r, "disaster-zone").sources), ["tag:disaster", "tag:natural disaster"])
    isTrue("order-in-the-court", packHas(r, "order-in-the-court", ["tag:lawyers", "tag:lawyer"]))
    isTrue("drive-in-double", packHas(r, "drive-in-double", ["tag:b-movie", "tag:b movie"]))
    isTrue("one-season-only", packHas(r, "one-season-only", ["genre:Mini-Series"]))
    isFalse("one-season-only no longer says in order", instr(1, recipeOfKey(r, "one-season-only").personality, "in order") > 0)
    isTrue("starport", packHas(r, "starport", ["genre:Science Fiction", "genre:Sci-Fi"]))
    isTrue("game-night", packHas(r, "game-night", ["genre:Game Show"]))
    eqList("couch-talk", sourceKeysOf(recipeOfKey(r, "couch-talk").sources), ["genre:Talk", "genre:Talk Show", "tag:talk show", "tag:chat show"])
    eqList("matinee-tears tags", tagKeysOf(recipeOfKey(r, "matinee-tears").sources), ["tag:soap opera"])
    isTrue("sideline", packHas(r, "sideline", ["genre:Sport"]))
    isTrue("open-road", packHas(r, "open-road", ["genre:Travel"]))
    isTrue("simmer", packHas(r, "simmer", ["genre:Food"]))
    isTrue("fixer-hour", packHas(r, "fixer-hour", ["genre:Home and Garden"]))
    isTrue("curtain-call", packHas(r, "curtain-call", ["genre:Musical"]))
    eqList("dead-drop", sourceKeysOf(recipeOfKey(r, "dead-drop").sources), ["tag:spy", "tag:heist", "tag:espionage"])
    isTrue("dead-drop's Thriller is a filter", RulesNameIn("Thriller", recipeOfKey(r, "dead-drop").filters.genres))
    eqList("docs-and-dusters", sourceKeysOf(recipeOfKey(r, "docs-and-dusters").sources), ["genre:Documentary", "tag:biography"])
    isNone("docs-and-dusters has no filter", recipeOfKey(r, "docs-and-dusters").filters)
    isFalse("docs-and-dusters does not source History", RulesNameIn("genre:History", sourceKeysOf(recipeOfKey(r, "docs-and-dusters").sources)))
    isFalse("front-lines does not source War & Politics", RulesNameIn("genre:War & Politics", sourceKeysOf(recipeOfKey(r, "front-lines").sources)))
    isTrue("noir-nights", packHas(r, "noir-nights", ["genre:Film-Noir"]))
    isFalse("neon-rain no longer has neo-noir", RulesNameIn("tag:neo-noir", sourceKeysOf(recipeOfKey(r, "neon-rain").sources)))
    isTrue("kung-fu-theater", packHas(r, "kung-fu-theater", ["genre:Martial Arts", "tag:samurai"]))
    silver = ""
    for each key in sourceKeysOf(recipeOfKey(r, "silver-screen").sources)
        if left(key, 10) = "yearRange:"
            silver = key
        end if
    end for
    eqStr("silver-screen's years are 1920 to 1949", silver, "yearRange:1920:1949")
end sub

function packHas(recipes as object, key as string, wanted as object) as boolean
    have = sourceKeysOf(recipeOfKey(recipes, key).sources)
    for each w in wanted
        if not RulesNameIn(w, have)
            return false
        end if
    end for
    return true
end function

' The tag sources of `sources`, as sourceKeysOf spells them.
function tagKeysOf(sources as object) as object
    out = []
    for each key in sourceKeysOf(sources)
        if left(key, 4) = "tag:"
            out.push(key)
        end if
    end for
    return out
end function

' Whodunit Isles is Tea Time's mystery lane (#999). Continental Drift's first studio list stays short.
sub theWorldRecipesTakeTheirStudios()
    r = v3Recipes()
    tea = recipeOfKey(r, "tea-time").theme.themeStudios
    whodunit = recipeOfKey(r, "whodunit-isles")
    eqInt("the same number of British studios", whodunit.theme.themeStudios.count(), tea.count())
    for i = 0 to tea.count() - 1
        isTrue("studio " + RulesNumberOf(i) + " is Tea Time's", RulesStrEq(whodunit.theme.themeStudios[i].kind, tea[i].kind) and RulesStrEq(whodunit.theme.themeStudios[i].folded, tea[i].folded))
    end for
    eqList("Whodunit Isles' filter", whodunit.filters.genres, ["Mystery", "Crime"])
    for each key in ["continental-drift", "seoul-sundays", "masala-hour", "telenovela-tonight"]
        isTrue(key + " has studios", recipeOfKey(r, key).theme.themeStudios.count() > 0)
    end for
    isTrue("continental-drift stays short", recipeOfKey(r, "continental-drift").theme.themeStudios.count() <= 8)
    eqInt("seoul-sundays has 5", recipeOfKey(r, "seoul-sundays").theme.themeStudios.count(), 5)
    eqInt("telenovela-tonight has 4", recipeOfKey(r, "telenovela-tonight").theme.themeStudios.count(), 4)
end sub

' #998: a title whose only genre is Martial Arts (TVDb) reaches Kung Fu Theater; the filter must not drop it.
sub aMartialArtsOnlyTitleLandsOnKungFuTheater()
    kungFu = recipeOfKey(v3Recipes(), "kung-fu-theater")
    items = [
        { id: idOf(1), kind: "movie", libraryId: idOf(&hA0), genres: ["Martial Arts"] },
        { id: idOf(2), kind: "movie", libraryId: idOf(&hA0), genres: ["Martial Arts", "Family"] },
        { id: idOf(3), kind: "movie", libraryId: idOf(&hA0), genres: ["Comedy"] }
    ]
    names = built("the collection names", CollectionNamesNew([]))
    library = TestSnapshotOf(items, [], [])
    resolved = RecipeResolverResolve(kungFu, idOf(&h5E), 0, names, LibraryNamesNew(library, names))
    isTrue("the recipe resolves", resolved.ok)
    if resolved.ok
        evaluated = PoolEvaluateUnder(resolved.value, library, KidStatusPolicyOfRecipe(kungFu))
        isTrue("the pool evaluates", evaluated.ok)
        if evaluated.ok
            kept = []
            for each entry in evaluated.value.items
                kept.push(entry.id)
            end for
            eqList("the Martial Arts titles are kept, the comedy is not", kept, [idOf(1), idOf(2)])
        end if
    end if
end sub

sub aShippedKeyStaysAtItsNumberOrIsRetiredWithIt()
    recipes = v3Recipes()
    later = shipped().version + 1
    first = recipes[0]
    moved = withFirst(recipeCopy(first, { number: first.number + 1 }))
    isTrue("a shipped number never changes", problemsNow(catalogOf(moved, later)).count() > 0)

    dropped = []
    for i = 1 to recipes.count() - 1
        dropped.push(recipes[i])
    end for
    isTrue("dropped without retiring", problemsNow(catalogOf(dropped, later)).count() > 0)
    keyOnly = catalogWith(dropped, later, shipped().leftovers, [first.key], [])
    isTrue("retired without its number", problemsNow(keyOnly).count() > 0)
    retired = catalogWith(dropped, later, shipped().leftovers, [first.key], [first.number])
    eqInt("retired with its number", problemsNow(retired).count(), 0)

    noLeftovers = []
    movedLeftovers = []
    for each leftover in shipped().leftovers
        if leftover.number <> 199
            noLeftovers.push(leftover)
            movedLeftovers.push(leftover)
        else
            movedLeftovers.push(leftoversCopy(leftover, { number: 198 }))
        end if
    end for
    isTrue("a leftovers dropped", problemsNow(catalogWith(recipes, later, noLeftovers, [], [])).count() > 0)
    isTrue("a leftovers moved", problemsNow(catalogWith(recipes, later, movedLeftovers, [], [])).count() > 0)
end sub

' --- this port's own tests ------------------------------------------------------------------------------------------------------

sub portTheCatalogIsBuiltOnceAndKept()
    again = StarterCatalog()
    isTrue("the first call's result is kept in m", again.ok)
    kept = shipped()
    kept.probe = "same object"
    isTrue("a second call gives the same catalog, not a new build", RulesStrEq(StarterCatalog().value.lookup("probe"), "same object"))
    kept.delete("probe")
    isTrue("the probe is gone", type(StarterCatalog().value.lookup("probe")) = "Invalid")
end sub

sub portEveryRecipeIsBuiltByTheCheckedConstructor()
    ' The built recipe is what RecipeNew gives: derived fields are filled in, the lists are the catalog's own.
    for each recipe in v3Recipes()
        isTrue(recipe.key + " kidSafe follows the band", recipe.kidSafe = RulesStrEq(recipe.band, "kids"))
        isTrue(recipe.key + " is curated", recipe.curated)
        isTrue(recipe.key + " is in its band", LineupInRange(RecipeBandNumbers(recipe.band), recipe.number))
    end for
    isTrue("laugh-track has theme genres", RulesNameIn("Comedy", recipeOfKey(v3Recipes(), "laugh-track").themeGenres))
    isTrue("laugh-track has theme tags", RulesNameIn("sitcom", recipeOfKey(v3Recipes(), "laugh-track").themeTags))
end sub

sub portTheExclusionRuleOfTheKotlinRecipeHelper()
    kids = [srcGenre("Kid A")]
    anime = [srcGenre("Anime"), srcTag("anime")]
    eqInt("kids band", CatalogExclusionsOf("kids", false, false, false, kids, anime, []).count(), 0)
    eqInt("kids band even opt-in", CatalogExclusionsOf("kids", false, false, true, kids, anime, []).count(), 0)
    eqList("an anime-only channel", sourceKeysOf(CatalogExclusionsOf("world", false, true, false, kids, anime, [])), ["genre:Kid A"])
    eqList("an opt-in channel", sourceKeysOf(CatalogExclusionsOf("premium", false, false, true, kids, anime, [])), ["genre:Kid A"])
    eqList("any other channel", sourceKeysOf(CatalogExclusionsOf("general", false, false, false, kids, anime, [])), ["genre:Kid A", "genre:Anime", "tag:anime"])
    eqInt("the shared list is not changed", kids.count(), 1)
end sub

sub portABadSpecFailsTheBuildWithTheKotlinsMessage()
    shared = built("the shared lists", CatalogShared())
    base = { band: "kids", number: 4, key: "x-kid", name: "X", says: "x", sources: [["tag", "a"]] }
    bad = CatalogRecipeOf(base, shared)
    isFalse("a kids recipe with no ceiling", bad.ok)
    eqStr("its reason", bad.reason, "A young-band recipe has a rating ceiling, any other has none")
    base.rating = "R"
    eqStr("a ceiling above PG", CatalogRecipeOf(base, shared).reason, "The ceiling is above the band's limit")
    base.rating = "G"
    isTrue("with a ceiling it builds", CatalogRecipeOf(base, shared).ok)
    base.number = 104
    eqStr("a number outside the band", CatalogRecipeOf(base, shared).reason, "The number is outside the band")
    base.number = 4
    base.sources = [["tag", ""]]
    isFalse("a source with no name", CatalogRecipeOf(base, shared).ok)
    base.sources = [["tag", "a"]]
    base.filters = { notGenres: [], kind: "movie" }
    isFalse("an empty notGenres list", CatalogRecipeOf(base, shared).ok)
    base.filters = invalid
    base.anchors = [["collection", "word", "!!"]]
    eqStr("a word anchor that does not start with a letter", CatalogRecipeOf(base, shared).reason, "A word starts and ends with a letter or digit")
    base.anchors = [["library", "exact", "a"]]
    eqStr("an anchor of a kind that is not one", CatalogRecipeOf(base, shared).reason, "An anchor is a collection, a title or a studio")
    base.anchors = invalid
    base.format = "series"
    eqStr("a format that is not one", CatalogRecipeOf(base, shared).reason, "A theme format is films or shortSeries")
end sub

sub portTheFingerprintRefusesWhatTheKotlinRefuses()
    withExtras = { kind: "genre", name: "Comedy", extras: [{ name: "x", value: 1 }] }
    recipe = recipeOf("beta", 110, [], [withExtras])
    isNone("a source with extras has no fingerprint", fingerprintOf(recipe))
    filters = built("the filters", CatalogFiltersOf({ kind: "movie" }))
    filters.extras = [{ name: "x", value: 1 }]
    themed = recipeCopy(v3Recipes()[0], { filters: filters })
    isNone("filters with extras have none", fingerprintOf(themed))
    ' A fingerprint is remembered on the recipe and is the same when asked again.
    again = recipeOf("gamma", 110, [], invalid)
    one = fingerprintOf(again)
    eqStr("asked twice", fingerprintOf(again), one)
    eqInt("16 hex digits", len(one), 16)
    isNone("a copy does not carry the memory", recipeCopy(again, { name: "Other" }).lookup("fingerprintMemo"))
end sub

sub portTheFingerprintIsOverUtf8Bytes()
    ' "caf" + e-acute is 3 + 2 bytes, so its text is "5:caf" + the character; the worked fingerprint depends on it.
    cafe = "caf" + chr(233)
    eqList("the UTF-8 bytes of cafe", [RulesNumberOf(Utf8Bytes(cafe).count())], ["5"])
    a = fingerprintOf(recipeOf("delta", 110, [], [srcTag(cafe)]))
    b = fingerprintOf(recipeOf("delta", 110, [], [srcTag("cafe")]))
    isFalse("an accent changes it", RulesStrEq(a, b))
end sub

sub portTheManifestsAreTheReferencesAndEveryCatalogTwoRecipeIsInThem()
    eqInt("manifest 1", m.manifests[0].recipes.count(), 95)
    eqInt("manifest 2", m.manifests[1].recipes.count(), 95)
    eqInt("manifest 3", m.manifests[2].recipes.count(), 95)
    eqInt("manifest 4", m.manifests[3].recipes.count(), 95)
    eqInt("manifest 5", m.manifests[4].recipes.count(), 95)
    eqInt("manifest 6", m.manifests[5].recipes.count(), 95)
    eqInt("manifest 7", m.manifests[6].recipes.count(), 95)
    eqInt("catalog 2", v2Recipes().count(), 95)
    for each manifest in m.manifests
        expected = 2
        if manifest.version >= 8
            expected = 4
        end if
        eqInt("manifest " + RulesNumberOf(manifest.version) + " leftovers", manifest.leftovers.count(), expected)
    end for
    eqList("catalog 2's keys are manifest 2's, in order", keysOf(v2Recipes()), keysOf(m.manifests[1].recipes))
    eqSet("the shipped keys are the newest manifest's", keysOf(v3Recipes()), keysOf(m.manifests.peek().recipes))
end sub

sub portEveryFrozenFingerprintOfTheShippedCatalogIsReproduced()
    ' The key check, written out recipe by recipe so a failure names the recipe.
    for each recipe in v3Recipes()
        entry = manifestEntry(m.manifests.peek(), recipe.key)
        eqStr(recipe.key + " fingerprint", fingerprintOf(recipe), entry.fingerprint)
    end for
    for each recipe in v2Recipes()
        entry = manifestEntry(m.manifests[1], recipe.key)
        eqStr("catalog 2 " + recipe.key + " fingerprint", fingerprintOf(recipe), entry.fingerprint)
    end for
end sub

sub portTheLeftoversAreBuiltByTheCheckedConstructor()
    for each leftover in shipped().leftovers
        again = LeftoversRecipeNew({ key: leftover.key, name: leftover.name, personality: leftover.personality, number: leftover.number, maxRating: leftover.maxRating })
        isTrue(leftover.key + " builds again", again.ok)
    end for
    kids = LeftoversRecipeNew({ key: "kids-odds-and-ends", name: "x", personality: "x", number: 33, maxRating: invalid })
    eqStr("a kids leftovers with no ceiling is refused", kids.reason, "A young band's leftovers need a ceiling within the band's limit")
end sub

sub portEverKidSafeKeysListEachKeyOnce()
    ever = shipped().everKidSafeKeys
    eqInt("each once", RecipeDistinct(ever).count(), ever.count())
    isTrue("the kids' leftovers is one", RulesNameIn("kids-odds-and-ends", ever))
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}
    ' The reference's NO_NAMES and NO_LIBRARY: no collection has a name and the library holds none.
    m.noNames = CollectionNamesNew([]).value
    m.noLibrary = LibraryNamesNew(PoolSnapshotOf([], [], []).value, m.noNames)

    ' The catalog is built once and kept: the first call is the build, which is timed (the figure for the device checklist).
    clock = CreateObject("roTimespan")
    clock.mark()
    m.catalog = StarterCatalog()
    buildMs = clock.totalMilliseconds()
    clock.mark()
    cached = StarterCatalog()
    cachedMs = clock.totalMilliseconds()
    if not m.catalog.ok
        print "FAIL the catalog does not build: " + m.catalog.reason
        m.failed = m.failed + 1
        print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
        return
    end if
    print "TIMING catalog build " + buildMs.toStr() + " ms, then cached " + cachedMs.toStr() + " ms, " + m.catalog.value.recipes.count().toStr() + " recipes"

    clock.mark()
    m.v2 = v2RecipesOf(RefCatalogV2Specs())
    v2Ms = clock.totalMilliseconds()
    m.manifests = RefManifests()
    print "TIMING catalog 2 build " + v2Ms.toStr() + " ms"

    starter = "StarterCatalogTest"
    catalogThree = "CatalogV3Test"
    manifestGroup = "CatalogManifestTest"
    own = "Port"
    for each group in [starter, catalogThree, manifestGroup, own]
        m.tests[group] = 0
    end for

    clock.mark()
    begin(starter, "theCatalogHasSeventyToAHundredRecipes") : theCatalogHasSeventyToAHundredRecipes()
    begin(starter, "keysAndNumbersAreUniqueAcrossRecipesAndLeftovers") : keysAndNumbersAreUniqueAcrossRecipesAndLeftovers()
    begin(starter, "noShippedKeyOrNumberIsRetired") : noShippedKeyOrNumberIsRetired()
    begin(starter, "namesAreUniqueIgnoringCase") : namesAreUniqueIgnoringCase()
    begin(starter, "everyNameAndPersonalityIsWritten") : everyNameAndPersonalityIsWritten()
    begin(starter, "everyBandKeepsAtLeastHalfItsNumbersFree") : everyBandKeepsAtLeastHalfItsNumbersFree()
    begin(starter, "everyBandHasRecipes") : everyBandHasRecipes()
    begin(starter, "kidRecipesCarryACeilingNoHigherThanPg") : kidRecipesCarryACeilingNoHigherThanPg()
    begin(starter, "grownUpRecipesCarryNoCeiling") : grownUpRecipesCarryNoCeiling()
    begin(starter, "theYoungBandsAreAgeOrderedAndCapped") : theYoungBandsAreAgeOrderedAndCapped()
    begin(starter, "everyRecipeResolvesWithinTheRulesListLimits") : everyRecipeResolvesWithinTheRulesListLimits()
    begin(starter, "afterHoursIsTheOnlyOptInRecipe") : afterHoursIsTheOnlyOptInRecipe()
    begin(starter, "theLeftoversChannelsAreWhereTheyShouldBe") : theLeftoversChannelsAreWhereTheyShouldBe()
    begin(starter, "noNameContainsARealNetworkName") : noNameContainsARealNetworkName()
    begin(starter, "everySourceIsPortableAndEveryKeyIsAValidRecipeKey") : everySourceIsPortableAndEveryKeyIsAValidRecipeKey()
    begin(starter, "recipeLooksUpByKey") : recipeLooksUpByKey()
    begin(starter, "theShippedCatalogIsThemedThroughout") : theShippedCatalogIsThemedThroughout()
    begin(starter, "theCatalogIsAStarterCatalogView") : theCatalogIsAStarterCatalogView()
    begin(starter, "noRecipeListsTwoSourcesThatDifferOnlyByCase") : noRecipeListsTwoSourcesThatDifferOnlyByCase()

    begin(catalogThree, "everyGenreIsATmdbGenreOrAKnownScraperSpelling") : everyGenreIsATmdbGenreOrAKnownScraperSpelling()
    begin(catalogThree, "theOptInRecipesKeepEveryCatalogTwoSource") : theOptInRecipesKeepEveryCatalogTwoSource()
    begin(catalogThree, "everyRecipeIsThemedAndCurated") : everyRecipeIsThemedAndCurated()
    begin(catalogThree, "theFourAnimeChannelsAreAnimeOnly") : theFourAnimeChannelsAreAnimeOnly()
    begin(catalogThree, "noKidRecipeHasFamily") : noKidRecipeHasFamily()
    begin(catalogThree, "laughTrackIsComedyAloneAndComedyCountyIsGenreComedy") : laughTrackIsComedyAloneAndComedyCountyIsGenreComedy()
    begin(catalogThree, "catalogGapsAreClosed") : catalogGapsAreClosed()
    begin(catalogThree, "theNicheRecipesHaveTheLowerBarAndNoOtherRecipeDoes") : theNicheRecipesHaveTheLowerBarAndNoOtherRecipeDoes()
    begin(catalogThree, "theLowerBarIsSixHoursAndTheStandardIsTwelve") : theLowerBarIsSixHoursAndTheStandardIsTwelve()
    begin(catalogThree, "aMartialArtsOnlyTitleLandsOnKungFuTheater") : aMartialArtsOnlyTitleLandsOnKungFuTheater()
    begin(catalogThree, "everyQualifyingBarIsHandledByName") : everyQualifyingBarIsHandledByName()
    begin(catalogThree, "aKidRecipeCannotCarryTheLowerBar") : aKidRecipeCannotCarryTheLowerBar()
    begin(catalogThree, "comedyCountyKeepsSatireDesksKeyAndNumber") : comedyCountyKeepsSatireDesksKeyAndNumber()
    begin(catalogThree, "theFormatPromisesAreWhereTheyShouldBe") : theFormatPromisesAreWhereTheyShouldBe()
    begin(catalogThree, "mustAlsoMatchFiltersAreWhereTheyShouldBe") : mustAlsoMatchFiltersAreWhereTheyShouldBe()
    begin(catalogThree, "aV2CollectionHintBecomesAnExactCollectionAnchorUnlessAnAnchorCoversIt") : aV2CollectionHintBecomesAnExactCollectionAnchorUnlessAnAnchorCoversIt()
    begin(catalogThree, "noRecipeHasCollectionHints") : noRecipeHasCollectionHints()
    begin(catalogThree, "keysNumbersBandsCeilingsAndOptInMatchCatalogTwo") : keysNumbersBandsCeilingsAndOptInMatchCatalogTwo()
    begin(catalogThree, "grownUpRecipesKeepTheKidsGenreExclusionsAndAnimeAndKidRecipesHaveNone") : grownUpRecipesKeepTheKidsGenreExclusionsAndAnimeAndKidRecipesHaveNone()
    begin(catalogThree, "guestOnlyIsExactlyTheYearRangeRecipes") : guestOnlyIsExactlyTheYearRangeRecipes()
    begin(catalogThree, "everyKidRecipeStaysKidSafe") : everyKidRecipeStaysKidSafe()
    begin(catalogThree, "theAnchorPortIsPinnedPerRecipe") : theAnchorPortIsPinnedPerRecipe()
    begin(catalogThree, "theThemeStudiosArePinnedPerRecipe") : theThemeStudiosArePinnedPerRecipe()
    print "TIMING starter and v3 tests " + clock.totalMilliseconds().toStr() + " ms"

    clock.mark()
    begin(manifestGroup, "theShippedCatalogKeepsEveryManifest") : theShippedCatalogKeepsEveryManifest()
    begin(manifestGroup, "versionFourIsVersionThreeEntryForEntry") : versionFourIsVersionThreeEntryForEntry()
    begin(manifestGroup, "versionFiveChangesOnlyTheRecipesTheCatalogGapsNames") : versionFiveChangesOnlyTheRecipesTheCatalogGapsNames()
    begin(manifestGroup, "versionSixChangesOnlyTheKidsRecipesIssue591Names") : versionSixChangesOnlyTheKidsRecipesIssue591Names()
    begin(manifestGroup, "theKidsRecipesTightenedAtVersionSixHaveTheirNewSources") : theKidsRecipesTightenedAtVersionSixHaveTheirNewSources()
    begin(manifestGroup, "versionSevenChangesOnlyTheRecipesThePackNames") : versionSevenChangesOnlyTheRecipesThePackNames()
    begin(manifestGroup, "thePackRecipesHaveTheirNewSources") : thePackRecipesHaveTheirNewSources()
    begin(manifestGroup, "theWorldRecipesTakeTheirStudios") : theWorldRecipesTakeTheirStudios()
    begin(manifestGroup, "theQualifyingBarIsInTheFingerprintOnlyWhenItIsNotTheStandardOne") : theQualifyingBarIsInTheFingerprintOnlyWhenItIsNotTheStandardOne()
    print "TIMING the manifests of the shipped catalog " + clock.totalMilliseconds().toStr() + " ms"
    begin(manifestGroup, "versionThreeKeepsEveryKeyNumberBandAndCeiling") : versionThreeKeepsEveryKeyNumberBandAndCeiling()
    begin(manifestGroup, "versionTwoKeepsEveryVersionOneKeyNumberAndBand") : versionTwoKeepsEveryVersionOneKeyNumberAndBand()
    begin(manifestGroup, "everyGrownUpRecipeExcludesTheKidsGenresAndKidRecipesKeepTheirSources") : everyGrownUpRecipeExcludesTheKidsGenresAndKidRecipesKeepTheirSources()
    begin(manifestGroup, "catalogSourcesCarryNoExtras") : catalogSourcesCarryNoExtras()
    begin(manifestGroup, "theKidsLeftoversKeyIsAlwaysShippedWithACeiling") : theKidsLeftoversKeyIsAlwaysShippedWithACeiling()
    begin(manifestGroup, "theFingerprintIsAFixedFunctionOfTheCanonicalText") : theFingerprintIsAFixedFunctionOfTheCanonicalText()
    begin(manifestGroup, "whatARecipeAirsIsInTheFingerprint") : whatARecipeAirsIsInTheFingerprint()
    begin(manifestGroup, "everKidSafeKeysHoldEveryKidSafeKeyOfTheCatalogAndEveryManifest") : everKidSafeKeysHoldEveryKidSafeKeyOfTheCatalogAndEveryManifest()
    begin(manifestGroup, "theEverKidSafeKeysAreStillTheVersionOneSet") : theEverKidSafeKeysAreStillTheVersionOneSet()
    begin(manifestGroup, "aChangeToWhatARecipeAirsNeedsANewerVersion") : aChangeToWhatARecipeAirsNeedsANewerVersion()
    begin(manifestGroup, "aShippedKeyStaysAtItsNumberOrIsRetiredWithIt") : aShippedKeyStaysAtItsNumberOrIsRetiredWithIt()

    begin(own, "port: the catalog is built once and kept") : portTheCatalogIsBuiltOnceAndKept()
    begin(own, "port: every recipe is built by the checked constructor") : portEveryRecipeIsBuiltByTheCheckedConstructor()
    begin(own, "port: the exclusion rule of the Kotlin recipe helper") : portTheExclusionRuleOfTheKotlinRecipeHelper()
    begin(own, "port: a bad spec fails the build with the Kotlin's message") : portABadSpecFailsTheBuildWithTheKotlinsMessage()
    begin(own, "port: the fingerprint refuses what the Kotlin refuses") : portTheFingerprintRefusesWhatTheKotlinRefuses()
    begin(own, "port: the fingerprint is over UTF-8 bytes") : portTheFingerprintIsOverUtf8Bytes()
    begin(own, "port: the manifests are the reference's") : portTheManifestsAreTheReferencesAndEveryCatalogTwoRecipeIsInThem()
    begin(own, "port: every frozen fingerprint is reproduced") : portEveryFrozenFingerprintOfTheShippedCatalogIsReproduced()
    begin(own, "port: the leftovers are built by the checked constructor") : portTheLeftoversAreBuiltByTheCheckedConstructor()
    begin(own, "port: the ever kid-safe keys list each key once") : portEverKidSafeKeysListEachKeyOnce()

    for each group in [starter, catalogThree, manifestGroup, own]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
