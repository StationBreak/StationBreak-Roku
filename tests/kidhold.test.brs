' Headless test for the kid hold and the grown-up hold of the pool (issue #7, slice 1): KidHold.bs, AnimatedFamilySignal.bs,
' KotlinText.bs, GrownUpHold.bs, PoolPolicy.bs and the policy handling of PoolEvaluator.bs.
'
' Ported one to one, same names and same data, from the reference's KidHoldTest.kt (48 tests), PoolEvaluatorGrownUpHoldTest.kt
' (11), the policy cases of PoolEvaluatorTest.kt (13: the "kid hold" and "grown-up policy" sections) and, for the no-break-space
' cases the reference's own tests do not have, Vega's animatedFamilySignal.test.ts (4 tests, 10 cases), read under kid-hold-5's
' absence rule (a rating is absent only when it has none or is only U+0020 spaces). Each Kotlin test is a `sub`
' named for it and is called from main() after begin(group, name), which counts it; scripts/test-runner.js asserts the number of
' tests of each group. The tests after those are this port's own (marked "port:"): the fail-closed edges the types of the
' reference rule out, and the code-point whitespace.
'
' The lists and version names of the reference are read from the reference's source at test time (scripts/gen-vectors.js,
' generateKidHold: RefKid...), and its kid-hold-4.json and kid-hold-5.json vectors too (RefKidHold4Cases, RefKidHold5Cases),
' and compared with the port's, so a change to the reference shows here.
' Test data is synthetic: invented item IDs, the reference's own test names for genres and studios.
' A backtick in JSON text stands for a double quote.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' One test begins: the group's count goes up and the checks that follow are labelled with its name.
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

' A rating (text or invalid) as text for a label.
function labelOf(value as dynamic) as string
    if value = invalid
        return "null"
    end if
    if (type(value) = "String" or type(value) = "roString") or (type(value) = "String" or type(value) = "roString")
        return "[" + value + "]"
    end if
    return type(value)
end function

' The text of the code points `codes`, so no source line holds an invisible character.
function chars(codes as object) as string
    text = ""
    for each code in codes
        text = text + chr(code)
    end for
    return text
end function

' n copies of `unit`, built by doubling. Not String(n, unit): on a Roku String() returns "" for a large n.
function repeatText(n as integer, unit as string) as string
    out = ""
    piece = unit
    remaining = n
    while remaining > 0
        if remaining mod 2 = 1
            out = out + piece
        end if
        remaining = remaining \ 2
        if remaining > 0
            piece = piece + piece
        end if
    end while
    return out
end function

' A canonical ID made of n in hex, zero padded.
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

function libId() as string
    return idOf(160)
end function

function showId() as string
    return idOf(1280)
end function

function animatedFamily() as object
    return ["Animation", "Family"]
end function

' --- builders (Snapshots.kt: movie, episode, series), every field given ---------------------------------------------------

function film(rating as dynamic, genres as object, studios as object) as object
    return TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: rating, genres: genres, tags: [], studios: studios })
end function

' The raw (server) shape of an item or series, which the snapshot builders take; the pool tests build their snapshots from these.
function rawFilm(n as integer, rating as dynamic, genres as object, studios as object) as object
    return { id: idOf(n), kind: "movie", libraryId: libId(), officialRating: rating, genres: genres, tags: [], studios: studios }
end function

function rawEpisode(n as integer, ofSeries as dynamic, rating as dynamic, genres as object) as object
    return { id: idOf(n), kind: "episode", libraryId: libId(), seriesId: ofSeries, officialRating: rating, genres: genres, tags: [], studios: [] }
end function

function rawSeries(id as string, rating as dynamic, genres as object, studios as object) as object
    return { id: id, officialRating: rating, genres: genres, tags: [], studios: studios }
end function

function filmWithId(n as integer, rating as dynamic, genres as object, studios as object) as object
    return TestItemOf({ id: idOf(n), kind: "movie", libraryId: libId(), officialRating: rating, genres: genres, tags: [], studios: studios })
end function

function filmTagged(rating as dynamic, tags as object) as object
    return TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: rating, genres: [], tags: tags, studios: [] })
end function

' An episode (id 2) of series `ofSeries` (an ID text, or invalid for none).
function episodeOf(rating as dynamic, ofSeries as dynamic, genres as object, studios as object) as object
    return TestItemOf({ id: idOf(2), kind: "episode", libraryId: libId(), seriesId: ofSeries, officialRating: rating, genres: genres, tags: [], studios: studios })
end function

function episodeWithId(n as integer, ofSeries as dynamic, rating as dynamic, genres as object) as object
    return TestItemOf({ id: idOf(n), kind: "episode", libraryId: libId(), seriesId: ofSeries, officialRating: rating, genres: genres, tags: [], studios: [] })
end function

function show(rating as dynamic, genres as object, studios as object) as object
    return seriesWithId(showId(), rating, genres, studios)
end function

function showTagged(rating as dynamic, tags as object) as object
    result = PoolSeriesOf({ id: showId(), officialRating: rating, genres: [], tags: tags, studios: [] })
    if not result.ok or type(result.value) <> "roAssociativeArray"
        check("the test series builds", false)
        return {}
    end if
    return result.value
end function

function seriesWithId(id as string, rating as dynamic, genres as object, studios as object) as object
    result = PoolSeriesOf({ id: id, officialRating: rating, genres: genres, tags: [], studios: studios })
    if not result.ok or type(result.value) <> "roAssociativeArray"
        check("the test series builds", false)
        return {}
    end if
    return result.value
end function

function madeForKids(entry as object, ofSeries as dynamic) as boolean
    return KidHoldIsMadeForKids(m.hold, entry, ofSeries)
end function

function passesCeiling(entry as object, ofSeries as dynamic, maxRating as dynamic) as boolean
    return KidHoldPassesCeiling(entry, ofSeries, maxRating)
end function

function signalOf(entry as object, ofSeries as dynamic) as boolean
    return KidHoldIsAnimatedFamily(entry, ofSeries)
end function

' =====================================================================================================================
' KidHoldTest.kt (48)
' =====================================================================================================================

sub kidRankPutsEachServerSpellingOnItsLevel()
    for each r in ["TV-Y", "TV-G", "G"]
        eqInt(r, KidHoldRank(r), 0)
    end for
    for each r in ["TV-Y7", "TV-Y7-FV"]
        eqInt(r, KidHoldRank(r), 1)
    end for
    for each r in ["PG", " pg ", "TV-PG", "tv-pg", "TV-PG-V"]
        eqInt(r, KidHoldRank(r), 2)
    end for
    eqInt("PG-13", KidHoldRank("PG-13"), 3)
    eqInt("TV-14-DLSV", KidHoldRank("TV-14-DLSV"), 4)
    eqInt("R", KidHoldRank("R"), 5)
    for each r in ["TV-MA", "NC-17"]
        eqInt(r, KidHoldRank(r), 6)
    end for
    eqInt("TV-X", KidHoldRank("TV-X"), 7)
end sub

sub kidRankReadsAnythingElseAsUnrated()
    for each r in ["Approved", "NR", "Unrated", "", "12Q"]
        isNone(r, KidHoldRank(r))
    end for
    isNone("null", KidHoldRank(invalid))
end sub

sub aMovieMustHaveAKidTierAtOrBelowTheCeiling()
    isFalse("PG under PG (kid-hold-6 airs at most level 7)", passesCeiling(film("PG", [], []), invalid, "PG"))
    isTrue("G under PG", passesCeiling(film("G", [], []), invalid, "PG"))
    isTrue("TV-Y7 under PG", passesCeiling(film("TV-Y7", [], []), invalid, "PG"))
    isFalse("TV-PG under PG", passesCeiling(film("TV-PG", [], []), invalid, "PG"))
    isFalse("Approved under PG", passesCeiling(film("Approved", [], []), invalid, "PG"))
    isFalse("null under PG", passesCeiling(film(invalid, [], []), invalid, "PG"))
    isFalse("empty under PG", passesCeiling(film("", [], []), invalid, "PG"))
end sub

sub anEpisodeWithNoOwnRatingTakesItsKnownSeries()
    isTrue("empty, series TV-Y7", passesCeiling(episodeOf("", showId(), [], []), show("TV-Y7", [], []), "PG"))
    isTrue("null, series TV-Y7", passesCeiling(episodeOf(invalid, showId(), [], []), show("TV-Y7", [], []), "PG"))
    isFalse("empty, series TV-PG", passesCeiling(episodeOf("", showId(), [], []), show("TV-PG", [], []), "PG"))
end sub

sub aKnownSeriesWithARatingMustPassWhateverTheEpisodeSays()
    isFalse("TV-Y episode, TV-PG series", passesCeiling(episodeOf("TV-Y", showId(), [], []), show("TV-PG", [], []), "PG"))
    isFalse("TV-Y episode, NR series", passesCeiling(episodeOf("TV-Y", showId(), [], []), show("NR", [], []), "PG"))
    isTrue("TV-Y episode, empty series rating", passesCeiling(episodeOf("TV-Y", showId(), [], []), show("", [], []), "PG"))
    isTrue("TV-Y episode, null series rating", passesCeiling(episodeOf("TV-Y", showId(), [], []), show(invalid, [], []), "PG"))
    isFalse("empty episode, null series rating", passesCeiling(episodeOf("", showId(), [], []), show(invalid, [], []), "PG"))
end sub

sub anEpisodeWhoseSeriesIsMissingFromTheSnapshotIsHeldOut()
    isFalse("G episode of a missing series", passesCeiling(episodeOf("G", showId(), [], []), invalid, "PG"))
end sub

sub anEpisodeWithNoSeriesIdIsCheckedOnItsOwnRating()
    isTrue("G, no series ID", passesCeiling(episodeOf("G", invalid, [], []), invalid, "PG"))
    isFalse("TV-PG, no series ID", passesCeiling(episodeOf("TV-PG", invalid, [], []), invalid, "PG"))
    isFalse("null, no series ID", passesCeiling(episodeOf(invalid, invalid, [], []), invalid, "PG"))
end sub

sub theCeilingIsCappedAtTvY7()
    for each cap in ["PG", "TV-PG", "PG-13", invalid]
        isTrue("TV-Y7 under " + labelOf(cap), passesCeiling(film("TV-Y7", [], []), invalid, cap))
        isFalse("PG under " + labelOf(cap), passesCeiling(film("PG", [], []), invalid, cap))
        isFalse("TV-PG under " + labelOf(cap), passesCeiling(film("TV-PG", [], []), invalid, cap))
    end for
    isTrue("G under G", passesCeiling(film("G", [], []), invalid, "G"))
    isFalse("TV-Y7 under G", passesCeiling(film("TV-Y7", [], []), invalid, "G"))
    isTrue("G under Approved", passesCeiling(film("G", [], []), invalid, "Approved"))
    isFalse("TV-Y7 under Approved", passesCeiling(film("TV-Y7", [], []), invalid, "Approved"))
end sub

sub aKidsGenreOnTheItemMakesItMadeForKids()
    for each g in ["children", "Kids", "Preschool", "Children" + chr(8217) + "s", "Pre-school"]
        isTrue(g, madeForKids(film(invalid, ["Comedy", g], []), invalid))
    end for
end sub

sub familyIsNotAKidsGenreAndAKidsTagCountsOnlyNextToAKidRating()
    isFalse("Family", madeForKids(film(invalid, ["Family"], []), invalid))
    isFalse("a kids tag and no rating", madeForKids(filmTagged(invalid, ["kids"]), invalid))
    isFalse("a kids tag on an R film", madeForKids(filmTagged("R", ["kids"]), invalid))
    isFalse("a children tag on a PG film", madeForKids(filmTagged("PG", ["children"]), invalid))
    isTrue("a Kids tag on a G film", madeForKids(filmTagged("G", ["Kids"]), invalid))
    isTrue("a children tag on a TV-Y7 film", madeForKids(filmTagged("TV-Y7", ["children"]), invalid))
    isFalse("nothing", madeForKids(film(invalid, [], []), invalid))
end sub

sub aKidStudioInAnySpellingCaseMakesItMadeForKids()
    isTrue("NICK JR.", madeForKids(film(invalid, [], ["Other Co", "NICK JR."]), invalid))
    isTrue("cbeebies", madeForKids(film(invalid, [], ["cbeebies"]), invalid))
    isFalse("Invented Pictures", madeForKids(film(invalid, [], ["Invented Pictures"]), invalid))
end sub

sub anEpisodeTakesAKnownSeriesGenreOrStudio()
    isTrue("series genre Kids", madeForKids(episodeOf(invalid, showId(), [], []), show(invalid, ["Kids"], [])))
    isTrue("series studio Noggin", madeForKids(episodeOf(invalid, showId(), [], []), show(invalid, [], ["Noggin"])))
    isFalse("series genre Drama", madeForKids(episodeOf(invalid, showId(), [], []), show(invalid, ["Drama"], [])))
end sub

sub anEpisodeWhoseSeriesIsMissingMatchesOnItsOwnNamesOnly()
    isFalse("no names", madeForKids(episodeOf(invalid, showId(), [], []), invalid))
    isTrue("own studio Noggin", madeForKids(episodeOf(invalid, showId(), [], ["Noggin"]), invalid))
    isTrue("own genre Kids", madeForKids(episodeOf(invalid, showId(), ["Kids"], []), invalid))
end sub

sub aChildrensRatingWithOnlyAThemeGenreIsNotMadeForKids()
    isFalse("TV-Y", madeForKids(film("TV-Y", ["Adventure"], []), invalid))
    isFalse("TV-Y7", madeForKids(film("TV-Y7", ["Adventure"], []), invalid))
    isFalse("tv-y7-fv", madeForKids(film("tv-y7-fv", [], []), invalid))
    isFalse(" TV-Y7-FV ", madeForKids(film(" TV-Y7-FV ", [], []), invalid))
end sub

sub aGeneralAudienceRatingAloneIsNotMadeForKids()
    isFalse("TV-G", madeForKids(film("TV-G", [], []), invalid))
    isFalse("G", madeForKids(film("G", [], []), invalid))
    isFalse("PG", madeForKids(film("PG", [], []), invalid))
end sub

sub anEpisodeTakesAKidsTagFromItsKnownSeriesNextToAKidRating()
    isTrue("empty, series TV-Y7 with a kids tag", madeForKids(episodeOf("", showId(), [], []), showTagged("TV-Y7", ["kids"])))
    isFalse("empty, series TV-PG with a kids tag", madeForKids(episodeOf("", showId(), [], []), showTagged("TV-PG", ["kids"])))
    isFalse("empty, series TV-Y7 and no tag", madeForKids(episodeOf("", showId(), [], []), show("TV-Y7", [], [])))
    isFalse("empty, series TV-G", madeForKids(episodeOf("", showId(), [], []), show("TV-G", [], [])))
end sub

sub aMissingSeriesContributesNoRating()
    isFalse("empty, no series", madeForKids(episodeOf("", showId(), [], []), invalid))
    isFalse("TV-Y, no series (a children's rating alone is no evidence)", madeForKids(episodeOf("TV-Y", showId(), [], []), invalid))
end sub

sub anAnimationStudioMakesItMadeForKidsExceptTheOneLeftOff()
    isTrue("Pixar", madeForKids(film(invalid, [], ["Pixar"]), invalid))
    isTrue("dreamworks animation", madeForKids(film(invalid, [], ["dreamworks animation"]), invalid))
    isFalse("Studio Ghibli", madeForKids(film(invalid, [], ["Studio Ghibli"]), invalid))
    isFalse("Nelvana", madeForKids(film(invalid, [], ["Nelvana"]), invalid))
    isFalse("DreamWorks Pictures", madeForKids(film(invalid, [], ["DreamWorks Pictures"]), invalid))
end sub

' Names cached before the sync cleaned them may still hold stray characters; the hold reads the cleaned text.
sub aStudioWithEmbeddedControlOrFormatCharactersStillMatchesItsListedStudio()
    override = chr(&h202E)
    zeroWidth = chr(&h200B)
    isTrue("override inside Pixar", madeForKids(film(invalid, [], ["Pix" + override + "ar Animation Studios"]), invalid))
    isTrue("zero width inside Nickelodeon", madeForKids(film(invalid, [], ["Nick" + zeroWidth + "elodeon"]), invalid))
    isTrue("tab and paragraph separator around Pixar", madeForKids(film(invalid, [], [chars([9]) + "Pixar" + chars([&h2029])]), invalid))
    isTrue("override inside a series studio", madeForKids(episodeOf(invalid, showId(), [], []), show(invalid, [], ["No" + override + "ggin"])))
end sub

sub spacingBetweenWordsDoesNotMatter()
    isTrue("a tab is a space", madeForKids(film(invalid, [], ["Cartoon" + chars([9]) + "Network Studios"]), invalid))
    isTrue("a zero width space between fused words still matches", madeForKids(film(invalid, [], ["Cartoon" + chars([&h200B]) + "NetworkStudios"]), invalid))
    isTrue("a no-break space and an ideographic space between words match", madeForKids(film(invalid, [], ["Cartoon" + chars([&hA0, &h3000]) + "Network"]), invalid))
end sub

sub aStudioNameOfOnlyFormatCharactersMatchesNothing()
    isFalse("only format characters", madeForKids(film(invalid, [], [chars([&h202E, &h200B, &h2066, &hFEFF])]), invalid))
    isFalse("zero width and whitespace", madeForKids(film(invalid, [], [chars([&h200B]), chars([9, 10])]), invalid))
end sub

' --- The animated-family signal (added in kid-hold-3, unchanged by kid-hold-5 except that a known series' rating decides):
' animated + Family + a rating that is G, TV-G or unrated ---

sub anAnimatedFamilyGFilmIsMadeForKids()
    isTrue("G", madeForKids(film("G", animatedFamily(), []), invalid))
    isTrue("TV-G with other genres", madeForKids(film("TV-G", ["animation", "FAMILY", "Comedy"], []), invalid))
    isTrue(" g ", madeForKids(film(" g ", animatedFamily(), []), invalid))
    isTrue("isAnimatedFamily", signalOf(film("G", animatedFamily(), []), invalid))
end sub

sub anAnimatedFamilyTvGEpisodeTakesItsSeriesGenres()
    ep = episodeOf("TV-G", showId(), [], [])
    isTrue("both genres on the series", madeForKids(ep, show(invalid, animatedFamily(), [])))
    ' One genre on the episode, the other on the series.
    half = episodeOf("TV-G", showId(), ["Animation"], [])
    isTrue("one genre each", madeForKids(half, show(invalid, ["Family"], [])))
    ' A missing series contributes nothing.
    isFalse("no series", madeForKids(ep, invalid))
    ' The effective rating is the series' when the episode has none.
    isTrue("the series' rating", madeForKids(episodeOf(invalid, showId(), [], []), show("TV-G", animatedFamily(), [])))
end sub

sub anAnimatedFamilyEpisodeInAGrownUpRatedSeriesIsNot()
    isFalse("TV-G in TV-14", madeForKids(episodeOf("TV-G", showId(), [], []), show("TV-14", animatedFamily(), [])))
    isFalse("null in TV-PG", madeForKids(episodeOf(invalid, showId(), [], []), show("TV-PG", animatedFamily(), [])))
end sub

sub anAnimatedFamilyEpisodeInAKidRatedSeriesIsMadeForKidsWhateverItsOwnRating()
    ' The series rating decides (kid-hold-5): a TV-G series makes its TV-14 episode animated family.
    isTrue("TV-14 in TV-G", madeForKids(episodeOf("TV-14", showId(), [], []), show("TV-G", animatedFamily(), [])))
end sub

sub anUnratedAnimatedFamilyFilmIsMadeForKidsButFailsEveryCeiling()
    ceilings = KidHoldCeilingChoices()
    ceilings.push(invalid)
    for each r in [invalid, "", "  ", "NR", "not rated", "Approved", "Unrated", " UNRATED "]
        f = film(r, animatedFamily(), [])
        isTrue(labelOf(r), madeForKids(f, invalid))
        for each c in ceilings
            isFalse(labelOf(r) + " under " + labelOf(c), passesCeiling(f, invalid, c))
        end for
    end for
end sub

sub anAnimatedFamilyPg13FilmIsNot()
    for each r in ["PG", "PG-13", "TV-PG", "TV-14", "R", "TV-MA", "NC-17", "12A", "X"]
        isFalse(r, madeForKids(film(r, animatedFamily(), []), invalid))
    end for
end sub

sub aLiveActionFamilyGFilmIsNot()
    isFalse("Family, Comedy", madeForKids(film("G", ["Family", "Comedy"], []), invalid))
    isFalse("an animation tag", madeForKids(TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: "G", genres: ["Family"], tags: ["animation"], studios: [] }), invalid))
end sub

sub animatedWithoutFamilyIsNot()
    isFalse("Animation, Comedy", madeForKids(film("G", ["Animation", "Comedy"], []), invalid))
    isFalse("Animation alone, unrated", madeForKids(film(invalid, ["Animation"], []), invalid))
    isFalse("isAnimatedFamily", signalOf(film("G", ["Animation"], []), invalid))
end sub

sub seriesLevelMatchesTheSameLists()
    isTrue("Kids", KidHoldIsSeriesMadeForKids(m.hold, show(invalid, ["Kids"], [])))
    isTrue("Noggin", KidHoldIsSeriesMadeForKids(m.hold, show(invalid, [], ["Noggin"])))
    isFalse("TV-Y7 alone", KidHoldIsSeriesMadeForKids(m.hold, show("TV-Y7", [], [])))
    isTrue("TV-Y7 with a Kids tag", KidHoldIsSeriesMadeForKids(m.hold, showTagged("TV-Y7", ["Kids"])))
    isFalse("PG with a Kids tag", KidHoldIsSeriesMadeForKids(m.hold, showTagged("PG", ["Kids"])))
    isTrue("TV-G animated family", KidHoldIsSeriesMadeForKids(m.hold, show("TV-G", animatedFamily(), [])))
    isTrue("null animated family", KidHoldIsSeriesMadeForKids(m.hold, show(invalid, animatedFamily(), [])))
    isFalse("TV-G", KidHoldIsSeriesMadeForKids(m.hold, show("TV-G", [], [])))
    isFalse("TV-14 animated family", KidHoldIsSeriesMadeForKids(m.hold, show("TV-14", animatedFamily(), [])))
    isFalse("Family", KidHoldIsSeriesMadeForKids(m.hold, show(invalid, ["Family"], [])))
    isFalse("Drama", KidHoldIsSeriesMadeForKids(m.hold, show(invalid, ["Drama"], [])))
end sub

sub theVersionIsKidHoldFifteen()
    eqStr("the version name", KidHoldVersionName(), "kid-hold-15")
end sub

sub theManifestIsFrozenUnderItsVersionName()
    eqStr("the version name", KidHoldVersionName(), "kid-hold-15")
    eqList("the kids genres", KidHoldGenres(), ["Children", "Children's", "Children" + chr(8217) + "s", "Childrens", "Kids", "Kid", "Preschool", "Pre-school"])
end sub

' The first 38 studios are those of kid-hold-1; the animation studios of kid-hold-2 come after them.
function channelAndLabelStudios() as integer
    return 38
end function

function firstOf(names as object, size as integer) as object
    out = []
    for i = 0 to size - 1
        out.push(names[i])
    end for
    return out
end function

function afterFirst(names as object, size as integer) as object
    out = []
    for i = size to names.count() - 1
        out.push(names[i])
    end for
    return out
end function

sub theStudioListIsFrozenUnderItsVersionName()
    eqList("the channel and label studios", firstOf(KidHoldStudios(), channelAndLabelStudios()), firstOf(RefKidStudios(), channelAndLabelStudios()))
    eqInt("the count", KidHoldStudios().count(), RefKidStudios().count())
    eqList("the first and the last of the 38", [KidHoldStudios()[0], KidHoldStudios()[37]], ["Nickelodeon", "HiT Entertainment"])
end sub

sub theAnimationStudiosFollowTheChannelAndLabelStudios()
    eqList("the animation studios", afterFirst(KidHoldStudios(), channelAndLabelStudios()), afterFirst(RefKidStudios(), channelAndLabelStudios()))
    eqList("the first and the last", [KidHoldStudios()[38], KidHoldStudios()[58]], ["Walt Disney Animation Studios", "DHX Media"])
end sub

' A change to the set is a new version name of BOTH holds: this test names both.
sub theChildrensRatingIsNoLongerFrozenEvidence()
    ' kid-hold-6 removed CHILDRENS_RATINGS: a children's rating alone is not evidence (ADR-0028); the two names move together.
    eqStr("the kid hold", KidHoldVersionName(), "kid-hold-15")
    eqStr("the grown-up hold", GrownUpHoldVersionName(), "grown-up-hold-16")
end sub

sub aChildrensRatingAloneIsNotMadeForKids()
    for each rating in ["TV-Y", "TV-Y7", "TV-Y7-FV", "TV-G", "G", "PG", "TV-PG", "R", "NR", "Approved", "", invalid]
        isFalse("rating " + labelOf(rating), madeForKids(film(rating, [], []), invalid))
    end for
    isFalse("TV-PG episode of a TV-Y7 series", madeForKids(episodeOf("TV-PG", showId(), [], []), show("TV-Y7", [], [])))
end sub

' The signal's lists are frozen under both hold versions: a change is a new version name of each.
sub theAnimatedFamilyListsAreFrozenUnderBothHoldVersions()
    eqStr("the kid hold", KidHoldVersionName(), "kid-hold-15")
    eqStr("the grown-up hold", GrownUpHoldVersionName(), "grown-up-hold-16")
    eqStr("the animation genre", AnimatedFamilyGenreAnimation(), "animation")
    eqStr("the family genre", AnimatedFamilyGenreFamily(), "family")
    eqList("the ratings", AnimatedFamilyRatings(), ["G", "TV-G", "TV-Y", "TV-Y7", "TV-Y7-FV", "Approved"])
    eqList("the unrated spellings", AnimatedFamilyUnratedSpellings(), ["NR", "NOT RATED", "UNRATED"])
end sub

' The grown-up hold follows kid-hold's predicate, so the two version names move together: a pinned pair.
sub theHoldVersionNamesMoveTogether()
    eqStr("the pair", KidHoldVersionName() + " " + GrownUpHoldVersionName(), "kid-hold-15 grown-up-hold-16")
end sub

sub dropsOf(name as string, entry as object, expected as boolean)
    if expected
        isTrue(name, testGrownUpDrops(m.hold, entry, invalid))
    else
        isFalse(name, testGrownUpDrops(m.hold, entry, invalid))
    end if
end sub

' The gate's behaviour is pinned under both version names: a change to any vector is a new version of each hold.
sub theGrownUpGateIsPinnedUnderBothHoldVersions()
    eqStr("the kid hold", KidHoldVersionName(), "kid-hold-15")
    eqStr("the grown-up hold", GrownUpHoldVersionName(), "grown-up-hold-16")
    dropsOf("G animated family", film("G", animatedFamily(), []), true)
    dropsOf("TV-Y alone", film("TV-Y", [], []), false)
    dropsOf("TV-Y kids genre", film("TV-Y", ["Kids"], []), true)
    dropsOf("G kid studio", film("G", [], ["Pixar"]), true)
    dropsOf("G kid studio, nudity tag", TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: "G", genres: [], tags: ["nudity"], studios: ["Pixar"] }), false)
    dropsOf("PG kids genre", film("PG", ["Kids"], []), false)
    dropsOf("PG kid studio", film("PG", [], ["Pixar"]), false)
    dropsOf("unrated animated family", film(invalid, animatedFamily(), []), false)
    dropsOf("NR animated family", film("NR", animatedFamily(), []), false)
    dropsOf("TV-PG kid studio", film("TV-PG", [], ["Pixar"]), false)
    dropsOf("R kids genre", film("R", ["Kids"], []), false)
    dropsOf("live-action family PG", film("PG", ["Family"], []), false)
    dropsOf("R drama", film("R", [], []), false)
    ' An episode: the series is read; a missing series fails the kid ceiling, so it is kept.
    kidsShow = show("TV-Y7", ["Kids"], [])
    isTrue("TV-Y7 episode of a TV-Y7 kids series", testGrownUpDrops(m.hold, episodeOf("TV-Y7", showId(), [], []), kidsShow))
    isFalse("TV-Y7 kids-genre episode, no series", testGrownUpDrops(m.hold, episodeOf("TV-Y7", showId(), ["Kids"], []), invalid))
    ' kid-hold-5: the series rating decides, so an off-rated episode of a TV-Y7 series drops too.
    isTrue("TV-PG episode of a TV-Y7 kids series", testGrownUpDrops(m.hold, episodeOf("TV-PG", showId(), [], []), kidsShow))
end sub

sub theUnratedSpellingsTrimAllWhitespace()
    for each rating in [chars([9]) + "UNRATED", " not rated" + chars([10]), chars([&h0B]) + "nr "]
        isTrue("rating " + labelOf(rating), signalOf(film(rating, animatedFamily(), []), invalid))
    end for
end sub

sub aKidsChoiceNeverLetsThroughWhatTheStoredCeilingHeldBack()
    stored = ["TV-Y", "TV-G", "G", "TV-Y7", "TV-Y7-FV", "PG", "TV-PG", "PG-13", "TV-14", "R", "TV-MA", "NC-17", "TV-X", "Approved", "NR", "Bogus", "", invalid]
    probes = ["TV-Y", "G", "TV-Y7", "PG", "TV-PG", "PG-13", "R", "Approved", "NR"]
    choices = KidHoldCeilingChoices()
    for each s in stored
        choice = KidHoldKidsChoiceFor(s)
        known = false
        for each c in choices
            if RulesStrEq(c, choice)
                known = true
            end if
        end for
        isTrue(labelOf(s) + " -> " + choice + " is a choice", known)
        for each p in probes
            if passesCeiling(film(p, [], []), invalid, choice)
                isTrue(p + " airs under " + choice + " but not under " + labelOf(s), passesCeiling(film(p, [], []), invalid, s))
            end if
        end for
    end for
    eqStr("TV-G", KidHoldKidsChoiceFor("TV-G"), "G")
    eqStr("TV-Y7-FV", KidHoldKidsChoiceFor("TV-Y7-FV"), "TV-Y7")
    eqStr("TV-PG", KidHoldKidsChoiceFor("TV-PG"), "PG")
    eqStr("R", KidHoldKidsChoiceFor("R"), "PG")
    eqStr("null", KidHoldKidsChoiceFor(invalid), "PG")
    eqStr("Bogus", KidHoldKidsChoiceFor("Bogus"), "G")
end sub

sub everyCeilingChoiceLetsThroughExactlyTheRatingsUpToIt()
    ratings = ["TV-Y", "TV-G", "G", "TV-Y7", "TV-Y7-FV", "PG", "TV-PG", "PG-13", "R", "TV-MA"]
    choices = KidHoldCeilingChoices()
    eqInt("the first choice's tier", KidHoldRank(choices[0]), 0)
    eqInt("the second choice's tier", KidHoldRank(choices[1]), 1)
    eqInt("the third choice's tier", KidHoldRank(choices[2]), 2)
    eqInt("the number of choices", choices.count(), 3)
    for each choice in choices
        ' kid-hold-6: nothing above level 7 airs on a kid channel, so PG airs what TV-Y7 airs.
        tier = KidHoldRank(choice)
        if tier > 1
            tier = 1
        end if
        for each r in ratings
            expected = KidHoldRank(r) <= tier
            actual = passesCeiling(film(r, [], []), invalid, choice)
            check(m.name + ": " + r + " under " + choice, actual = expected)
        end for
    end for
end sub

' --- kid-hold-5 (ADR-0019 addendum 2026-11-13): the rating of a known, rated series decides for its episodes ---

sub aKnownRatedSeriesDecidesForItsEpisodes()
    isTrue("TV-PG episode of a TV-Y series under PG", passesCeiling(episodeOf("TV-PG", showId(), [], []), show("TV-Y", [], []), "PG"))
    isTrue("NR episode of a TV-Y series under PG", passesCeiling(episodeOf("NR", showId(), [], []), show("TV-Y", [], []), "PG"))
    isTrue("TV-14 episode of a TV-Y7 series under TV-Y7", passesCeiling(episodeOf("TV-14", showId(), [], []), show("TV-Y7", [], []), "TV-Y7"))
    isFalse("TV-Y episode of a TV-PG series under PG", passesCeiling(episodeOf("TV-Y", showId(), [], []), show("TV-PG", [], []), "PG"))
    isFalse("TV-Y episode of an NR series under PG", passesCeiling(episodeOf("TV-Y", showId(), [], []), show("NR", [], []), "PG"))
    isFalse("TV-Y episode of a Not Rated series under PG", passesCeiling(episodeOf("TV-Y", showId(), [], []), show("Not Rated", [], []), "PG"))
    isFalse("G episode of a TV-Y7 series under G", passesCeiling(episodeOf("G", showId(), [], []), show("TV-Y7", [], []), "G"))
end sub

sub aKnownSeriesWithNoRatingFallsBackToTheEpisode()
    isFalse("empty series rating, TV-PG episode", passesCeiling(episodeOf("TV-PG", showId(), [], []), show("", [], []), "PG"))
    isFalse("null series rating, TV-PG episode", passesCeiling(episodeOf("TV-PG", showId(), [], []), show(invalid, [], []), "PG"))
    isFalse("spaces series rating, TV-PG episode", passesCeiling(episodeOf("TV-PG", showId(), [], []), show("  ", [], []), "PG"))
    isTrue("null series rating, TV-Y episode", passesCeiling(episodeOf("TV-Y", showId(), [], []), show(invalid, [], []), "PG"))
end sub

sub theGrownUpHoldDropsOffRatedEpisodesOfAKidsSeries()
    kids = show("TV-Y", ["Children"], [])
    isTrue("TV-PG episode of a kids series", testGrownUpDrops(m.hold, episodeOf("TV-PG", showId(), [], []), kids))
    isTrue("Unrated episode of a kids series", testGrownUpDrops(m.hold, episodeOf("Unrated", showId(), [], []), kids))
    isFalse("TV-PG episode of an unrated kids series", testGrownUpDrops(m.hold, episodeOf("TV-PG", showId(), [], []), show(invalid, ["Children"], [])))
end sub

sub theAnimatedFamilySignalTakesTheSeriesRatingWhenPresent()
    af = animatedFamily()
    isTrue("PG episode of a TV-Y series", signalOf(episodeOf("PG", showId(), af, []), show("TV-Y", [], [])))
    isFalse("TV-Y episode of a PG series", signalOf(episodeOf("TV-Y", showId(), af, []), show("PG", [], [])))
    isFalse("PG episode of a spaces series", signalOf(episodeOf("PG", showId(), af, []), show(" ", [], [])))
end sub

' kid-hold-5's absence (EpisodeRating.isAbsent): the rating facts' `spaces`, no rating or only U+0020 spaces.
sub aSeriesRatingIsAbsentOnlyWhenNullOrEmptyAfterTrimmingSpaces()
    for each absent in [invalid, "", " ", "   "]
        isTrue("[" + labelOf(absent) + "]", RatingFactsOf(absent).spaces)
    end for
    for each present in [chr(9), chr(&h00A0), chr(&h3000), " " + chr(9) + " ", "TV-Y", chr(10), " " + chr(10)]
        isFalse("[" + labelOf(present) + "]", RatingFactsOf(present).spaces)
    end for
end sub

sub aSeriesRatingOfOtherWhitespaceIsPresentSoItFailsTheKidCeiling()
    for each odd in [chr(9), chr(&h00A0), chr(&h3000)]
        isFalse("TV-Y episode of a series rated " + labelOf(odd), passesCeiling(episodeOf("TV-Y", showId(), [], []), show(odd, [], []), "PG"))
        isTrue("TV-Y episode of a spaces series", passesCeiling(episodeOf("TV-Y", showId(), [], []), show("  ", [], []), "PG"))
    end for
end sub

' =====================================================================================================================
' Vega's animatedFamilySignal.test.ts: Kotlin whitespace (#39). Kotlin counts U+00A0, U+2007 and U+202F as whitespace.
' Under kid-hold-5 a rating is absent only when it has none or is only U+0020 spaces, so a rating of any other whitespace
' is present and off the ladder, and fails the signal.
' =====================================================================================================================

function noBreakSpaces() as object
    return [chr(&h00A0), chr(&h2007), chr(&h202F)]
end function

sub aRatingOfOnlyANoBreakSpaceIsBlankSoTheEpisodeFallsBackToItsSeriesRating()
    ' The episode's rating is still Kotlin-blank (facts.blank), but kid-hold-5 reads a present series rating as the decisive
    ' one, so the series' TV-Y or TV-MA decides here.
    for each space in noBreakSpaces()
        kidSeries = seriesWithId(idOf(1), "TV-Y", animatedFamily(), [])
        adultSeries = seriesWithId(idOf(2), "TV-MA", animatedFamily(), [])
        kidEpisode = episodeWithId(11, idOf(1), space + space, animatedFamily())
        adultEpisode = episodeWithId(12, idOf(2), space + space, animatedFamily())
        isTrue("U+" + labelOfCode(space) + " episode of a TV-Y series", AnimatedFamilyHolds(kidEpisode, kidSeries))
        isFalse("U+" + labelOfCode(space) + " episode of a TV-MA series", AnimatedFamilyHolds(adultEpisode, adultSeries))
    end for
end sub

' kid-hold-5 reads a rating as absent only when it has none or is only U+0020 spaces: a rating of only no-break spaces is
' present and off the ladder, so it is neither absent nor a spelling, and the signal fails for it.
sub aRatingOfOnlyANoBreakSpaceIsPresentSoItFailsTheSignal()
    for each space in noBreakSpaces()
        isFalse("U+" + labelOfCode(space) + " film", AnimatedFamilyHolds(filmWithId(20, space, animatedFamily(), []), invalid))
        isFalse("U+" + labelOfCode(space) + " series", AnimatedFamilyHoldsForSeries(seriesWithId(idOf(21), space, animatedFamily(), [])))
    end for
end sub

sub anUnratedSpellingPaddedWithANoBreakSpaceTrimsToUnrated()
    for each space in noBreakSpaces()
        isTrue("U+" + labelOfCode(space) + " NR", AnimatedFamilyHolds(filmWithId(30, "NR" + space, animatedFamily(), []), invalid))
        isTrue("U+" + labelOfCode(space) + " not rated", AnimatedFamilyHolds(filmWithId(31, space + "not rated" + space, animatedFamily(), []), invalid))
    end for
end sub

sub uTwoHundredBIsNotWhitespaceARatingOfItIsNeitherBlankNorUnrated()
    isFalse("U+200B", AnimatedFamilyHolds(filmWithId(40, chr(&h200B), animatedFamily(), []), invalid))
end sub

function labelOfCode(text as string) as string
    return StrI(asc(text), 16)
end function

' =====================================================================================================================
' PoolEvaluatorGrownUpHoldTest.kt (11) and the policy cases of PoolEvaluatorTest.kt (13)
' =====================================================================================================================

' The rules of a library source (the library of the builders) with the exclusion JSON `exclusions` (an array text, or "") and the
' ceiling `maxRating` (text, or invalid). A backtick stands for a double quote.
function rulesOf(exclusions as string, maxRating as dynamic) as object
    members = ""
    if len(exclusions) > 0
        members = members + "`exclusions`:" + exclusions + ","
    end if
    if maxRating <> invalid
        members = members + "`maxRating`:`" + maxRating + "`,"
    end if
    text = "{`formatVersion`:1,`seed`:`0`,`sources`:[{`type`:`library`,`id`:`" + libId() + "`}]," + members + "`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"
    result = RulesReadText(jq(text))
    if not RulesStrEq(result.kind, "ok")
        check("the rules read", false)
        return {}
    end if
    return result.rules
end function

function jq(text as string) as string
    out = ""
    for i = 1 to len(text)
        c = mid(text, i, 1)
        if c = "`"
            out = out + Chr(34)
        else
            out = out + c
        end if
    end for
    return out
end function

function libraryRules() as object
    return rulesOf("", invalid)
end function

function fantasyExclusion() as string
    return "[{`type`:`genre`,`name`:`fantasy`}]"
end function

function snapshotOf(items as object, allSeries as object) as object
    return TestSnapshotOf(items, allSeries, [])
end function

' The pool of `rules` over `snapshot` under `policy`; the value of the result, or an empty one that fails the test.
function evaluate(rules as object, snapshot as object, policy as string) as object
    result = PoolEvaluateUnder(rules, snapshot, policy)
    if not result.ok
        check(m.name + ": the evaluation succeeds", false)
        return { items: [], counts: { excluded: 0, heldOut: 0, madeForKidsOut: 0, filteredOut: 0, blockedByCeiling: 0, episodesWithUnknownSeries: 0 } }
    end if
    ' Every case here also holds the kept tiers (PoolTierOf) to the worked-out ones, empty and then filled (#278).
    tiers = {}
    for pass = 1 to 2
        kept = PoolEvaluateUnder(rules, snapshot, policy, tiers)
        same = kept.ok
        if same
            same = FormatJson(numbersOf(kept.value)) = FormatJson(numbersOf(result.value)) and FormatJson(kept.value.counts) = FormatJson(result.value.counts)
        end if
        if not same
            check(m.name + ": the pool with kept tiers is the same", false)
        end if
    end for
    return result.value
end function

' The IDs of the pool's items as the numbers they were made from (the last two hex digits of the ID: every ID here is under 256).
function numbersOf(pool as object) as object
    out = []
    for each entry in pool.items
        out.push(Val(right(entry.id, 2), 16))
    end for
    return out
end function

sub eqNumbers(label as string, actual as object, expected as object)
    ok = actual.count() = expected.count()
    if ok
        for i = 0 to expected.count() - 1
            if actual[i] <> expected[i]
                ok = false
            end if
        end for
    end if
    check(m.name + ": " + label, ok)
end sub

function kidsRules() as object
    return rulesOf("", "PG")
end function

sub aGRatedAnimatedFamilyFilmIsDroppedFromGrownUpAndKeptByAKidPool()
    snap = snapshotOf([rawFilm(1, "G", animatedFamily(), [])], [])
    grownUp = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqNumbers("the grown-up pool is empty", numbersOf(grownUp), [])
    eqInt("made for kids out", grownUp.counts.madeForKidsOut, 1)
    eqNumbers("the kid pool keeps it", numbersOf(evaluate(kidsRules(), snap, PoolPolicyKidsOnly())), [1])
end sub

sub anUnratedAnimatedFamilyFilmIsKeptByGrownUpAndHeldOutOfAKidPool()
    for each rating in [invalid, "NR", "Not Rated"]
        snap = snapshotOf([rawFilm(1, rating, animatedFamily(), [])], [])
        grownUp = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
        eqNumbers("grown-up keeps rating " + labelOf(rating), numbersOf(grownUp), [1])
        eqInt("nothing dropped, rating " + labelOf(rating), grownUp.counts.madeForKidsOut, 0)
        kids = evaluate(kidsRules(), snap, PoolPolicyKidsOnly())
        eqNumbers("kid pool holds out rating " + labelOf(rating), numbersOf(kids), [])
    end for
end sub

sub aKidStudioFilmRatedTvPgIsKeptByGrownUp()
    snap = snapshotOf([rawFilm(1, "TV-PG", [], ["Pixar"])], [])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqNumbers("kept", numbersOf(pool), [1])
    eqInt("nothing dropped", pool.counts.madeForKidsOut, 0)
    eqInt("the kid pool is empty", evaluate(kidsRules(), snap, PoolPolicyKidsOnly()).items.count(), 0)
end sub

sub aKidStudioFilmRatedPgIsFamilyAndKeptByGrownUp()
    snap = snapshotOf([rawFilm(1, "PG", [], ["Pixar"])], [])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqNumbers("kept", numbersOf(pool), [1])
    eqInt("nothing dropped", pool.counts.madeForKidsOut, 0)
end sub

sub aKidStudioFilmRatedGIsDroppedFromGrownUp()
    snap = snapshotOf([rawFilm(1, "G", [], ["Pixar"])], [])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqNumbers("dropped", numbersOf(pool), [])
    eqInt("made for kids out", pool.counts.madeForKidsOut, 1)
end sub

' grown-up-hold-3 (ADR-0026): a kid studio spelled with a blank-width letter between its words still counts.
sub aKidStudioSpelledWithAHangulFillerIsDroppedFromGrownUpAtG()
    snap = snapshotOf([rawFilm(1, "G", [], ["Cartoon" + chars([&h3164]) + "Network"]), rawFilm(2, "G", [], ["Other Co"])], [])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqNumbers("the look-alike is dropped", numbersOf(pool), [2])
    eqInt("made for kids out", pool.counts.madeForKidsOut, 1)
    eqNumbers("the kid pool keeps it", numbersOf(evaluate(kidsRules(), snap, PoolPolicyKidsOnly())), [1])
end sub

sub aKidStudioSeriesRatedTv14WithTv14EpisodesIsKeptByGrownUp()
    snap = snapshotOf([rawEpisode(1, idOf(96), "TV-14", []), rawEpisode(2, idOf(96), "TV-14", [])], [rawSeries(idOf(96), "TV-14", [], ["Pixar"])])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqNumbers("kept", numbersOf(pool), [1, 2])
    eqInt("nothing dropped", pool.counts.madeForKidsOut, 0)
end sub

sub aKidsGenreFilmRatedAboveTheKidCeilingIsKeptByGrownUp()
    snap = snapshotOf([rawFilm(1, "PG-13", ["Kids"], []), rawFilm(2, "R", [], ["Pixar"]), rawFilm(3, "TV-Y7", ["Kids"], [])], [])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqNumbers("kept", numbersOf(pool), [1, 2])
    eqInt("made for kids out", pool.counts.madeForKidsOut, 1)
end sub

sub grownUpKeepsALiveActionFamilyPgFilm()
    snap = snapshotOf([rawFilm(1, "PG", ["Family", "Comedy"], []), rawFilm(2, "PG", ["Animation", "Family"], [])], [])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqNumbers("kept", numbersOf(pool), [1, 2])
    eqInt("nothing dropped", pool.counts.madeForKidsOut, 0)
end sub

sub anEpisodeWhoseSeriesIsMissingFromTheSnapshotIsDroppedWithNoCeiling()
    snap = snapshotOf([rawEpisode(1, idOf(96), "TV-Y", [])], [])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqNumbers("kept", numbersOf(pool), [])
    eqInt("not a made-for-kids drop", pool.counts.madeForKidsOut, 0)
    eqInt("blocked", pool.counts.blockedByCeiling, 1)
end sub

sub madeForKidsOutCountsOnlyWhatIsDropped()
    snap = snapshotOf([rawFilm(1, "TV-Y", ["Kids"], []), rawFilm(2, invalid, ["Kids"], []), rawFilm(3, invalid, [], ["Pixar"]), rawFilm(4, "G", animatedFamily(), []), rawFilm(5, "R", [], [])], [])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqInt("made for kids out", pool.counts.madeForKidsOut, 2)
    eqInt("held out", pool.counts.heldOut, 0)
    eqNumbers("kept", numbersOf(pool), [2, 3, 5])
end sub

sub dropsFromGrownUpIsMadeForKidsAndWithinTheWidestKidCeiling()
    kept = filmWithId(1, "TV-PG", [], ["Pixar"])
    dropped = filmWithId(2, "G", animatedFamily(), [])
    isFalse("kept", testGrownUpDrops(m.hold, kept, invalid))
    isTrue("dropped", testGrownUpDrops(m.hold, dropped, invalid))
end sub

' --- PoolEvaluatorTest.kt: the kid hold (spec 18) ---

function heldSnapshot() as object
    kidShow = idOf(64)
    grownShow = idOf(65)
    goneShow = idOf(66)
    return snapshotOf([
        rawFilm(1, "G", ["Kids"], []),
        rawFilm(2, "PG", ["Fantasy"], []),
        rawEpisode(3, kidShow, "TV-PG", []),
        rawFilm(4, "Approved", ["Kids"], []),
        rawEpisode(5, goneShow, "G", ["Drama"]),
        rawEpisode(6, grownShow, "TV-Y", [])
    ], [
        rawSeries(kidShow, "TV-PG", ["Kids"], []),
        rawSeries(grownShow, "TV-Y", ["Drama"], [])
    ])
end function

sub anUnheldEvaluationIsTodaysPoolWithNothingHeldOut()
    r = rulesOf("", "PG-13")
    pool = evaluate(r, heldSnapshot(), PoolPolicyOpen())
    eqInt("held out", pool.counts.heldOut, 0)
    plain = PoolEvaluate(r, heldSnapshot())
    isTrue("PoolEvaluate is the open policy", plain.ok)
    eqNumbers("the same pool", numbersOf(plain.value), numbersOf(pool))
    eqInt("the same blocked", plain.value.counts.blockedByCeiling, pool.counts.blockedByCeiling)
end sub

sub theLadderIsUnchangedWhenNotHeld()
    pool = evaluate(rulesOf("", "PG-13"), heldSnapshot(), PoolPolicyOpen())
    ' The TV-PG episode and the Approved movie are kept; only the unknown-series episode is blocked.
    eqNumbers("kept", numbersOf(pool), [1, 2, 3, 4, 6])
    eqInt("blocked by the ceiling", pool.counts.blockedByCeiling, 1)
    eqInt("held out", pool.counts.heldOut, 0)
end sub

sub aHeldPgChannelKeepsOnlyTheKidsTierUnderTheKidTable()
    pool = evaluate(rulesOf("", "PG"), heldSnapshot(), PoolPolicyKidsOnly())
    ' kid-hold-6: only the G kids movie is in the kids tier. The TV-Y Drama episode has a kid rating but no evidence (family); the
    ' TV-PG kids episode is family; the Approved kids movie is unrated (adult); the Fantasy movie and the episode of an unknown series
    ' are not kids either. All five are held out, none blocked.
    eqNumbers("kept", numbersOf(pool), [1])
    eqInt("held out", pool.counts.heldOut, 5)
    eqInt("blocked by the ceiling", pool.counts.blockedByCeiling, 0)
    eqInt("excluded", pool.counts.excluded, 0)
end sub

sub anEpisodeOfAMissingSeriesThatFailsTheGateIsHeldOutNotCountedUnknown()
    snap = snapshotOf([rawEpisode(1, idOf(66), "G", [])], [])
    pool = evaluate(rulesOf("", "PG"), snap, PoolPolicyKidsOnly())
    eqNumbers("kept", numbersOf(pool), [])
    eqInt("held out", pool.counts.heldOut, 1)
    eqInt("unknown series", pool.counts.episodesWithUnknownSeries, 0)
    eqInt("blocked by the ceiling", pool.counts.blockedByCeiling, 0)
end sub

sub anEpisodeOfAMissingSeriesIsAdultEvenWithKidsNamesSoItIsHeldOut()
    snap = snapshotOf([rawEpisode(1, idOf(66), "G", ["Kids"])], [])
    pool = evaluate(rulesOf("", "PG"), snap, PoolPolicyKidsOnly())
    eqNumbers("kept", numbersOf(pool), [])
    eqInt("held out", pool.counts.heldOut, 1)
    eqInt("unknown series", pool.counts.episodesWithUnknownSeries, 0)
    eqInt("blocked by the ceiling", pool.counts.blockedByCeiling, 0)
end sub

sub exclusionsComeBeforeTheHold()
    pool = evaluate(rulesOf(fantasyExclusion(), "PG"), heldSnapshot(), PoolPolicyKidsOnly())
    ' The Fantasy movie, and the episode whose series is missing (a genre exclusion fails closed on it).
    eqInt("excluded", pool.counts.excluded, 2)
    ' kid-hold-6: the TV-PG kids episode (family), the Approved movie (unrated) and the TV-Y Drama episode (no evidence) are held out.
    eqInt("held out", pool.counts.heldOut, 3)
end sub

sub aHeldPoolsCountsAddUpToWhatMatched()
    snap = heldSnapshot()
    for each exclusions in ["", fantasyExclusion()]
        pool = evaluate(rulesOf(exclusions, "PG"), snap, PoolPolicyKidsOnly())
        c = pool.counts
        check(m.name + ": " + exclusions, snap.items.count() = pool.items.count() + c.excluded + c.heldOut + c.blockedByCeiling)
    end for
end sub

' A lineup build shares one map of tiers across channels of every policy (PoolTierOf, #278): the second policy reads what the first one filled.
sub oneMapOfTiersServesEveryPolicy()
    snap = grownUpSnapshot()
    tiers = {}
    for each policy in [PoolPolicyGrownUp(), PoolPolicyExplicitOnly(), PoolPolicyKidsOnly(), PoolPolicyCustom(), PoolPolicyGrownUp()]
        for each ceiling in ["PG", invalid]
            rules = rulesOf("", ceiling)
            fresh = PoolEvaluateUnder(rules, snap, policy)
            shared = PoolEvaluateUnder(rules, snap, policy, tiers)
            same = fresh.ok and shared.ok
            if same
                same = FormatJson(numbersOf(fresh.value)) = FormatJson(numbersOf(shared.value)) and FormatJson(fresh.value.counts) = FormatJson(shared.value.counts)
            end if
            check(m.name + ": " + policy, same)
        end for
    end for
    check(m.name + ": the map was filled", tiers.count() = snap.items.count())
    ' A kept tier is the one read: with the TV-Y film recorded as adult, the kid channel drops it.
    tiers[snap.items[0].id] = KidHoldTierAdult()
    seeded = PoolEvaluateUnder(rulesOf("", "PG"), snap, PoolPolicyKidsOnly(), tiers)
    check(m.name + ": the kept tier is used", seeded.ok and seeded.value.counts.heldOut = PoolEvaluateUnder(rulesOf("", "PG"), snap, PoolPolicyKidsOnly()).value.counts.heldOut + 1)
end sub

' The tier fails closed: a hold or an item with any one name list missing is adult.
sub aMissingNameListIsAdult()
    snap = grownUpSnapshot()
    entry = snap.items[0]
    check(m.name + ": the whole item is kids", KidHoldTierOf(m.hold, entry, invalid) = KidHoldTierKids())
    for each key in ["genres", "studios", "explicitTags", "adultGenres", "goreTags", "familyVetoTags", "familyVetoGenres", "explicitTierTags", "explicitTierGenres"]
        hold = {}
        hold.append(m.hold)
        hold[key] = invalid
        check(m.name + ": hold " + key, KidHoldTierOf(hold, entry, invalid) = KidHoldTierAdult())
    end for
    for each key in ["foldedGenres", "foldedTags", "foldedStudios2", "tidyGenres", "tidyTags"]
        broken = {}
        broken.append(entry)
        broken[key] = invalid
        check(m.name + ": item " + key, KidHoldTierOf(m.hold, broken, invalid) = KidHoldTierAdult())
        check(m.name + ": series " + key, KidHoldTierOf(m.hold, entry, broken) = KidHoldTierAdult())
    end for
end sub

' --- PoolEvaluatorTest.kt: the grown-up policy (ADR-0020) ---

function grownUpSnapshot() as object
    kidsSeries = idOf(80)
    pgSeries = idOf(81)
    return snapshotOf([
        rawFilm(1, "TV-Y", ["Kids"], []),
        rawFilm(2, "PG", [], []),
        rawFilm(3, "TV-PG", [], []),
        rawFilm(4, invalid, [], []),
        rawEpisode(5, kidsSeries, "TV-PG", []),
        rawEpisode(6, pgSeries, "TV-PG", []),
        rawFilm(7, "TV-Y7-FV", ["Kids"], [])
    ], [
        rawSeries(kidsSeries, "TV-Y7", ["Kids"], []),
        rawSeries(pgSeries, "TV-PG", [], [])
    ])
end function

sub aGrownUpPoolDropsAnItemRatedTvYAndCountsItApart()
    pool = evaluate(libraryRules(), grownUpSnapshot(), PoolPolicyGrownUp())
    eqNumbers("kept", numbersOf(pool), [2, 3, 4, 6])
    ' The TV-Y movie, the TV-Y7-FV movie, and the TV-PG episode of a TV-Y7 series: the series rating decides (kid-hold-5), so the
    ' episode is within the kid ceiling and made for kids.
    eqInt("made for kids out", pool.counts.madeForKidsOut, 3)
    eqInt("held out", pool.counts.heldOut, 0)
    eqInt("blocked by the ceiling", pool.counts.blockedByCeiling, 0)
end sub

sub aGrownUpPoolDropsAnEpisodeWhoseSeriesIsChildrensEvenWhenTheEpisodeIsOverTheKidCeiling()
    kidsSeries = idOf(80)
    ep = rawEpisode(1, kidsSeries, "TV-PG", [])
    allSeries = [rawSeries(kidsSeries, "TV-Y7", ["Kids"], [])]
    pool = evaluate(libraryRules(), snapshotOf([ep], allSeries), PoolPolicyGrownUp())
    eqNumbers("dropped", numbersOf(pool), [])
    eqInt("made for kids out", pool.counts.madeForKidsOut, 1)
    kidEpisode = rawEpisode(2, kidsSeries, "TV-Y7", [])
    dropped = evaluate(libraryRules(), snapshotOf([kidEpisode], allSeries), PoolPolicyGrownUp())
    eqNumbers("the kid episode is dropped", numbersOf(dropped), [])
    eqInt("made for kids out", dropped.counts.madeForKidsOut, 1)
end sub

sub aGrownUpPoolKeepsPgTvPgAndUnratedItems()
    snap = snapshotOf([rawFilm(1, "PG", [], []), rawFilm(2, "TV-PG", [], []), rawFilm(3, invalid, [], [])], [])
    pool = evaluate(libraryRules(), snap, PoolPolicyGrownUp())
    eqInt("kept", pool.items.count(), 3)
    eqInt("made for kids out", pool.counts.madeForKidsOut, 0)
end sub

sub aGrownUpPoolStillAppliesTheLadderCeilingToWhatItKeeps()
    pool = evaluate(rulesOf("", "PG"), grownUpSnapshot(), PoolPolicyGrownUp())
    ' TV-PG is on the PG step of the ladder; the unrated movie is blocked by the ceiling.
    eqInt("made for kids out", pool.counts.madeForKidsOut, 3)
    eqNumbers("kept", numbersOf(pool), [2, 3, 6])
    eqInt("blocked by the ceiling", pool.counts.blockedByCeiling, 1)
end sub

sub openAndKidsOnlyAreUnchangedByTheGrownUpPolicy()
    snap = grownUpSnapshot()
    open = evaluate(libraryRules(), snap, PoolPolicyOpen())
    eqInt("open keeps all", open.items.count(), 7)
    eqInt("open drops none", open.counts.madeForKidsOut, 0)
    plain = PoolEvaluate(libraryRules(), snap)
    eqNumbers("PoolEvaluate is open", numbersOf(plain.value), numbersOf(open))
    kids = evaluate(rulesOf("", "PG"), snap, PoolPolicyKidsOnly())
    eqInt("kids drops none to the grown-up count", kids.counts.madeForKidsOut, 0)
end sub

sub aGrownUpPoolsCountsAddUpToWhatMatched()
    snap = grownUpSnapshot()
    for each exclusions in ["", fantasyExclusion()]
        for each ceiling in [invalid, "PG"]
            pool = evaluate(rulesOf(exclusions, ceiling), snap, PoolPolicyGrownUp())
            c = pool.counts
            total = pool.items.count() + c.excluded + c.heldOut + c.madeForKidsOut + c.blockedByCeiling
            check(m.name + ": " + exclusions + " " + labelOf(ceiling), snap.items.count() = total)
        end for
    end for
end sub

' =====================================================================================================================
' This port's own cases: fail closed where the reference's types leave no room, and the code-point whitespace.
' =====================================================================================================================

sub portKotlinWhitespaceIsExactlyKotlins()
    yes = [9, 10, 11, 12, 13, 28, 29, 30, 31, 32, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288]
    for each code in yes
        isTrue("U+" + StrI(code, 16), KotlinIsWhitespace(code))
    end for
    ' 0x85, 0x180E, 0x200B to 0x200D, 0x2060, 0xFEFF and the neighbours of each range are not.
    for each code in [0, 8, 14, 27, 33, 133, 159, 161, 5759, 5761, 6158, 8191, 8203, 8204, 8205, 8231, 8234, 8238, 8240, 8286, 8288, 8288, 12287, 12289, 65279]
        isFalse("U+" + StrI(code, 16), KotlinIsWhitespace(code))
    end for
    eqInt("the number of whitespace code points", yes.count(), 28)
    ' KotlinSpaced replaces exactly the whitespace code points, one for one.
    for each code in yes
        eqStr("spaced U+" + StrI(code, 16), KotlinSpaced("a" + chr(code) + "b"), "a b")
    end for
    for each code in [133, 6158, 8203, 8204, 8205, 8288, 65279]
        text = "a" + chr(code) + "b"
        eqStr("not spaced U+" + StrI(code, 16), KotlinSpaced(text), text)
    end for
end sub

sub portKotlinBlankAndTrimMatchKotlin()
    isTrue("empty is blank", KotlinIsBlank(""))
    isTrue("spaces are blank", KotlinIsBlank("   "))
    isTrue("mixed whitespace is blank", KotlinIsBlank(chars([9, 10, 160, &h2007, &h202F, &h3000, 32])))
    isFalse("a letter is not blank", KotlinIsBlank(" a "))
    isFalse("a zero width space is not blank", KotlinIsBlank(chars([&h200B])))
    isFalse("a byte order mark is not blank", KotlinIsBlank(chars([&hFEFF])))
    isFalse("U+0085 is not blank", KotlinIsBlank(chars([&h85])))
    eqStr("trim both ends", KotlinTrim(chars([160, 32]) + "ab" + chars([&h2007, 9])), "ab")
    eqStr("trim keeps the inside", KotlinTrim(chars([160]) + "a" + chars([&h202F]) + "b" + chars([160])), "a" + chars([&h202F]) + "b")
    eqStr("trim of whitespace only", KotlinTrim(chars([160, &h2007])), "")
    eqStr("trim of nothing", KotlinTrim(""), "")
    eqStr("trim leaves U+200B", KotlinTrim(chars([&h200B]) + "a"), chars([&h200B]) + "a")
    eqStr("trim of an untrimmed text", KotlinTrim("abc"), "abc")
    ' A long text is trimmed without reading it a character at a time.
    padded = repeatText(5000, chr(160)) + "x" + repeatText(5000, chr(&h2007))
    eqStr("a long padded text", KotlinTrim(padded), "x")
    isTrue("a long blank text", KotlinIsBlank(repeatText(5000, chr(&h202F))))
end sub

sub portTheSnapshotsRatingIsTextOrNothingAndAnythingElseFailsClosed()
    ' The snapshot never builds these; a hand-made item that carries one must not be admitted.
    bad = film(invalid, animatedFamily(), [])
    bad.officialRating = 7
    bad.ratingFacts = RatingFactsOf(7)
    isFalse("a number as a rating is not an animated family rating", AnimatedFamilyRatingPasses(7))
    isFalse("a number as the item's rating does not make an animated family title", signalOf(bad, invalid))
    isFalse("a number is not a kid rating", KidHoldIsKidRated(bad, invalid))
    isNone("a number has no kid tier", KidHoldRank(7))
    isFalse("a number passes no ceiling", passesCeiling(bad, invalid, "PG"))
    flagged = film(invalid, [], [])
    flagged.officialRating = true
    flagged.ratingFacts = RatingFactsOf(true)
    isFalse("a boolean passes no ceiling", passesCeiling(flagged, invalid, "PG"))
    isTrue("the same item with no rating is an animated family title", signalOf(film(invalid, animatedFamily(), []), invalid))
    eqStr("a number as a stored ceiling is the lowest choice", KidHoldKidsChoiceFor(7), "G")
    ' A ceiling that is not text reads as no tier, the lowest; only a G or TV-Y film passes it.
    isFalse("a number as the ceiling lets a TV-Y7 film through", passesCeiling(film("TV-Y7", [], []), invalid, 7))
    isTrue("a number as the ceiling lets a G film through", passesCeiling(film("G", [], []), invalid, 7))
    ' A series that is not an object contributes nothing.
    isFalse("a series that is a string is no series", madeForKids(episodeOf("TV-PG", showId(), [], []), "TV-Y"))
    isFalse("a series that is a string passes nothing", passesCeiling(episodeOf("TV-Y", showId(), [], []), "TV-Y", "PG"))
end sub

sub portTheRatingFactsAreWhatTheHoldsRead()
    ' kind, absent, blank, spaces, name, rank, unrated of each rating, worked out once (RatingFacts.bs).
    none = RatingFactsOf(invalid)
    eqStr("none: kind", none.kind, "none")
    isTrue("none: absent", none.absent)
    isTrue("none: blank", none.blank)
    isTrue("none: spaces", none.spaces)
    isNone("none: name", none.name)
    eqInt("none: rank", none.rank, -1)
    empty = RatingFactsOf("")
    isTrue("empty: absent", empty.absent)
    isTrue("empty: blank", empty.blank)
    isTrue("empty: spaces", empty.spaces)
    isTrue("only U+0020 is spaces", RatingFactsOf("   ").spaces)
    isFalse("a tab is not spaces", RatingFactsOf(chr(9)).spaces)
    blanks = RatingFactsOf(chr(160) + chr(&h2007))
    isFalse("no-break spaces: not absent", blanks.absent)
    isTrue("no-break spaces: blank", blanks.blank)
    isFalse("no-break spaces: not spaces, so present to kid-hold-5", blanks.spaces)
    isNone("no-break spaces: no spelling", blanks.unrated)
    pg = RatingFactsOf(" pg ")
    eqStr("pg: name", pg.name, "PG")
    eqInt("pg: rank", pg.rank, 2)
    isFalse("pg: not blank", pg.blank)
    isNone("pg: no unrated spelling, it is on the ladder", pg.unrated)
    approved = RatingFactsOf("approved")
    eqStr("approved: name", approved.name, "Approved")
    eqInt("approved: rank", approved.rank, 0)
    nr = RatingFactsOf("nr" + chr(&h202F))
    isNone("nr: not on the ladder", nr.name)
    eqStr("nr: unrated spelling is trimmed and upper-cased", nr.unrated, "NR")
    eqStr("not rated", RatingFactsOf(chr(9) + "not rated").unrated, "NOT RATED")
    isNone("ten characters is no unrated spelling", RatingFactsOf("abcdefghij").unrated)
    eqStr("nine characters is kept for the comparison", RatingFactsOf("abcdefghi").unrated, "ABCDEFGHI")
    bad = RatingFactsOf(7)
    eqStr("a number: kind", bad.kind, "bad")
    isFalse("a number: not absent", bad.absent)
    isFalse("a number: not blank", bad.blank)
    eqInt("a number: rank", bad.rank, -1)
    isNone("a number: no name", bad.name)
    eqStr("an item without facts reads as bad", RatingFactsOfEntry({ isEpisode: false }).kind, "bad")
    isFalse("an item without facts is not an animated family title", AnimatedFamilyHolds({ isEpisode: false, officialRating: invalid, foldedGenres: ["animation", "family"] }, invalid))
    isFalse("an item without facts passes no kid ceiling", passesCeiling({ isEpisode: false, officialRating: "G" }, invalid, "PG"))
    isFalse("an item without facts passes no ladder ceiling", PoolPassesCeiling({ isEpisode: false, officialRating: "G" }, invalid, "R", false))
end sub

sub portAMegabyteOfNoBreakSpacesIsStillKotlinBlank()
    big = repeatText(1000000, chr(160))
    isTrue("KotlinIsBlank of a megabyte of U+00A0", KotlinIsBlank(big))
    eqStr("KotlinTrim of it", KotlinTrim(big), "")
    facts = RatingFactsOf(big)
    print "INFO nbsp-megabyte: len=" + len(big).toStr() + " blank=" + facts.blank.toStr() + " absent=" + facts.absent.toStr()
    isTrue("its facts are blank", facts.blank)
    isFalse("and it is not absent", facts.absent)
    isFalse("and it is not spaces", facts.spaces)
    isNone("and it is on no ladder", facts.name)
    ' kid-hold-5: a rating is absent only when it has none or is only U+0020 spaces, so a megabyte of no-break spaces is
    ' present and off the ladder, and the signal fails for it.
    isFalse("so an animated family film with it fails", AnimatedFamilyHolds(filmWithId(50, big, animatedFamily(), []), invalid))
    padded = RatingFactsOf(big + "NR" + big)
    isFalse("padded NR is not blank", padded.blank)
    eqStr("padded NR trims to the unrated spelling", padded.unrated, "NR")
    isTrue("an animated family film padded NR passes", AnimatedFamilyHolds(filmWithId(51, big + "NR" + big, animatedFamily(), []), invalid))
    long = RatingFactsOf(repeatText(100000, "x"))
    print "INFO letters-100k: blank=" + long.blank.toStr() + " absent=" + long.absent.toStr()
    isFalse("100,000 letters are not blank", long.blank)
    isNone("100,000 letters have no unrated spelling", long.unrated)
    isFalse("an animated family film with them does not pass", AnimatedFamilyHolds(filmWithId(52, repeatText(100000, "x"), animatedFamily(), []), invalid))
    ' A megabyte of ordinary spaces: the ladder trims them (U+0020 of any length), so "PG" in them is PG.
    spaces = RatingFactsOf(repeatText(1000000, " ") + "PG")
    eqStr("a megabyte of spaces then PG is PG", spaces.name, "PG")
end sub

function longSeriesSnapshot(episodes as integer, rating as string) as object
    raw = []
    for n = 1 to episodes
        raw.push(rawEpisode(n, idOf(96), invalid, animatedFamily()))
    end for
    return snapshotOf(raw, [rawSeries(idOf(96), rating, [], [])])
end function

function longSeriesTime(snapshot as object, policy as string) as integer
    best = 2147483647
    rules = rulesOf("", "PG")
    for pass = 1 to 2
        timer = CreateObject("roTimespan")
        result = PoolEvaluateUnder(rules, snapshot, policy)
        elapsed = timer.TotalMilliseconds()
        isTrue("the timed evaluation succeeds", result.ok)
        if elapsed < best
            best = elapsed
        end if
    end for
    return best
end function

sub portACostThatDoesNotGrowWithEpisodesTimesRatingLength()
    ' 40 episodes inherit a series rating that is 10 characters long, then one that is a million no-break spaces (Kotlin-blank, no
    ' rank). Reprocessed per episode the long one costs 40 times a pass over a million characters; read from the facts, worked out
    ' once when the snapshot is built, the evaluation never touches the text, so the two cost the same. The snapshots (and their
    ' facts) are built outside the timing; the rules too.
    shortSnapshot = longSeriesSnapshot(40, string(10, "x"))
    largeSnapshot = longSeriesSnapshot(40, repeatText(1000000, chr(160)))
    for each policy in [PoolPolicyKidsOnly(), PoolPolicyGrownUp(), PoolPolicyOpen()]
        base = longSeriesTime(shortSnapshot, policy)
        long = longSeriesTime(largeSnapshot, policy)
        isTrue(policy + ": a rating a hundred thousand times longer costs under twice the time (" + base.toStr() + " ms, " + long.toStr() + " ms)", long < 2 * base + 100)
    end for
    ' And the answers are the reference's: a series rating of only no-break spaces is present and off the ladder (kid-hold-5), so
    ' the animated-family signal fails and a kid pool holds every episode out. A rating longer than RatingMapMaxChars() is explicit,
    ' so a grown-up pool drops them too.
    kids = evaluate(rulesOf("", "PG"), largeSnapshot, PoolPolicyKidsOnly())
    eqInt("kid pool", kids.items.count(), 0)
    eqInt("kid pool: held out, nothing reaches the kid table", kids.counts.heldOut, 40)
    eqInt("kid pool: blocked by the ceiling", kids.counts.blockedByCeiling, 0)
    grown = evaluate(rulesOf("", invalid), largeSnapshot, PoolPolicyGrownUp())
    eqInt("grown-up pool drops them", grown.items.count(), 0)
end sub

sub portAFailedEvaluationIsNeverAPoolAndAMistypedKidsPolicyIsOneOfThem()
    ' The caller contract (PoolEvaluator.bs): ok false means an EMPTY pool for the channel, never a fallback to open.
    snap = heldSnapshot()
    for each typo in ["kidsOnly ", "kidsonly", "kids_only", "KIDSONLY", "kidOnly", "kids"]
        result = PoolEvaluateUnder(rulesOf("", "PG"), snap, typo)
        isFalse("[" + typo + "] fails", result.ok)
        isNone("[" + typo + "] gives no value to fall back on", result.value)
    end for
    isTrue("the correctly spelled one succeeds", PoolEvaluateUnder(rulesOf("", "PG"), snap, "kidsOnly").ok)
end sub

sub portTheGrownUpGateReadsJunkAsNothingToDrop()
    ' A rating that is not text and genres that are not a list, handed straight to the gate: the item is not made for kids on any
    ' name or rating (no rank, no spelling, no names), so a grown-up pool keeps it, as it keeps an item the reference reads as
    ' unclassified; the kid pool holds it out.
    junk = film(invalid, ["Kids"], ["Pixar"])
    junk.officialRating = 7
    junk.ratingFacts = RatingFactsOf(7)
    junk.foldedGenres = "Kids"
    junk.foldedStudios2 = 5
    isFalse("the grown-up gate does not drop it", testGrownUpDrops(m.hold, junk, invalid))
    isFalse("it is not made for kids", madeForKids(junk, invalid))
    isFalse("it passes no kid ceiling", passesCeiling(junk, invalid, invalid))
    isFalse("a series with non-list genres and a non-text rating is not made for kids", KidHoldIsSeriesMadeForKids(m.hold, { foldedGenres: 1, foldedStudios2: invalid, officialRating: 7, ratingFacts: RatingFactsOf(7) }))
    isFalse("a series that is not an object is not made for kids", KidHoldIsSeriesMadeForKids(m.hold, "Kids"))
    isFalse("nor is invalid", KidHoldIsSeriesMadeForKids(m.hold, invalid))
end sub

sub portAnUnknownPolicyFailsTheEvaluationInsteadOfFallingThroughToALooserOne()
    snap = heldSnapshot()
    for each policy in ["", "Open", "kids", "kidsonly", "KidsOnly", "grownup", "GrownUp", "kidsOnly "]
        result = PoolEvaluateUnder(rulesOf("", "PG"), snap, policy)
        isFalse("policy " + labelOf(policy), result.ok)
    end for
    isFalse("a policy that is not text", PoolEvaluateUnder(rulesOf("", "PG"), snap, 1).ok)
    isFalse("no policy", PoolEvaluateUnder(rulesOf("", "PG"), snap, invalid).ok)
    isFalse("an unknown policy fails even with no items", PoolEvaluateUnder(rulesOf("", "PG"), snapshotOf([], []), "nonsense").ok)
    eqStr("the reason", PoolEvaluateUnder(rulesOf("", "PG"), snap, "nonsense").reason, "The pool policy is not one of open, custom, kidsOnly and grownUp")
    isTrue("the three policies are known", PoolPolicyKnown(PoolPolicyOpen()) and PoolPolicyKnown(PoolPolicyKidsOnly()) and PoolPolicyKnown(PoolPolicyGrownUp()))
    eqStr("open", PoolPolicyOpen(), "open")
    eqStr("kidsOnly", PoolPolicyKidsOnly(), "kidsOnly")
    eqStr("grownUp", PoolPolicyGrownUp(), "grownUp")
end sub

sub portTheCeilingIsCheckedBeforeThePolicy()
    r = rulesOf("", "PG")
    r.maxRating = "PG-17"
    result = PoolEvaluateUnder(r, heldSnapshot(), "nonsense")
    eqStr("the ceiling's reason comes first", result.reason, "The rating ceiling is not on the ladder")
    result = PoolEvaluateUnder(r, heldSnapshot(), PoolPolicyKidsOnly())
    isFalse("a ceiling off the ladder fails under the kid hold too", result.ok)
end sub

sub portTheFiltersApplyAfterTheHoldAndBeforeTheCeiling()
    ' The reference's order: exclusions, the hold, the filters, then the ceiling. A genre filter that drops a held-in item is
    ' counted filteredOut, and an item the hold removes never reaches the filter.
    ' kid-hold-6: the kid ceiling caps at level 7, so a ceiling of G is what blocks the TV-Y7 kids film after the filter.
    r = rulesOf("", "G")
    r.filters = { genres: ["kids"] }
    snap = snapshotOf([rawFilm(1, "G", ["Kids"], []), rawFilm(2, "G", ["Adventure"], ["Pixar"]), rawFilm(3, "TV-Y7", ["Kids", "Drama"], []), rawFilm(4, "G", ["Drama"], [])], [])
    result = PoolEvaluateUnder(r, snap, PoolPolicyKidsOnly())
    isTrue("the evaluation succeeds", result.ok)
    if result.ok
        pool = result.value
        eqNumbers("kept", numbersOf(pool), [1])
        eqInt("held out", pool.counts.heldOut, 1)
        eqInt("filtered out", pool.counts.filteredOut, 1)
        eqInt("blocked by the ceiling", pool.counts.blockedByCeiling, 1)
    end if
end sub

sub portDuplicateIdsStillFailUnderEveryPolicy()
    snap = snapshotOf([rawFilm(1, "G", ["Kids"], []), rawFilm(1, "G", ["Kids"], [])], [])
    for each policy in [PoolPolicyOpen(), PoolPolicyKidsOnly(), PoolPolicyGrownUp()]
        result = PoolEvaluateUnder(rulesOf("", invalid), snap, policy)
        isFalse("policy " + policy, result.ok)
    end for
end sub

sub portAHoldedItemReadsTheSnapshotsFoldedNamesNotTheRawOnes()
    ' The snapshot folds names once (ASCII only): the Kelvin sign is not a K, so "KIDS" spelled with it is not a kids genre.
    isFalse("a Kelvin sign is not K", madeForKids(film(invalid, [chr(&h212A) + "ids"], []), invalid))
    isTrue("capitals fold", madeForKids(film(invalid, ["KIDS"], []), invalid))
    isFalse("a genre with a trailing space is not Kids", madeForKids(film(invalid, ["Kids "], []), invalid))
    isTrue("a studio with a trailing no-break space is cleaned, then matches", madeForKids(film(invalid, [], ["Pixar" + chr(160)]), invalid))
end sub

' =====================================================================================================================

sub runGroup(group as string)
    m.tests[group] = 0
end sub

' kid-hold-4.json (ADR-0026, Versioning), read from the reference at test time (gen-vectors.js, generateKidHold: RefKidHold4Cases):
' every case has no genres and no children's rating, so only the studio list decides. The kidHold4 and grownUpHold3Drops answers are
' asserted against the CURRENT holds (kid-hold-5, grown-up-hold-4), on purpose: those versions keep studio fold 2 unchanged, and no
' case here has an episode whose own rating differs from its series', so the series-rating rule of kid-hold-5 cannot change an
' answer. kid-hold-3's answer (studio fold 1 against the vector's kid studios) is checked on the snapshot's fold 1 names, so a
' case that only fold 2 matches is shown to be one.
sub kidHold4Vectors()
    cases = RefKidHold4Cases()
    eqInt("the cases were read", cases.count(), 154)
    fold1 = NameFoldNames(RefKidHold4Studios())
    for each listed in RefKidHold4Studios()
        isTrue("a vector kid studio is in the list: " + listed, KidHoldStudios().count() > 0 and listedIn(listed, KidHoldStudios()))
    end for
    for each c in cases
        series = invalid
        if c.kind = "episode"
            series = show(c.series.officialRating, [], c.series.studios)
            entry = episodeOf(c.officialRating, showId(), [], c.studios)
            ' kid-hold-5 judges an episode of a rated series on the series' rating alone, so the answers below stay true under
            ' it only while an episode's own rating equals its series' rating.
            isTrue(c.name + ": the episode's rating matches its series'", labelOf(c.officialRating) = labelOf(c.series.officialRating))
        else
            entry = film(c.officialRating, [], c.studios)
        end if
        isTrue(c.name + ": kid-hold-4 (and 6)", madeForKids(entry, series) = c.kidHold4)
        ' kid-hold-6 (ADR-0028) narrows the grown-up drop to the kids tier: grownUpHold3Drops holds only for a row whose rating is a kid one
        ' (ALL or 7); a made-for-kids row rated PG or TV-PG is family now and is kept.
        isTrue(c.name + ": grown-up-hold-5", testGrownUpDrops(m.hold, entry, series) = (c.grownUpHold3Drops and KidHoldIsKidRated(entry, series)))
        ' The interpreter holds a character beyond U+FFFF as two surrogate halves, which fold 1 (NameCleanStudio) drops one by
        ' one; a Roku holds it whole and fold 1 keeps it. So kid-hold-3 is only checked where no studio has one.
        if not anySurrogate(c.studios)
            old = PoolNameSetHasAny(fold1, entry.foldedStudios)
            if series <> invalid
                old = old or PoolNameSetHasAny(fold1, series.foldedStudios)
            end if
            isTrue(c.name + ": kid-hold-3", old = c.kidHold3)
        end if
    end for
end sub

' Whether any text of `texts` holds a surrogate half (the interpreter's form of a character beyond U+FFFF).
function anySurrogate(texts as object) as boolean
    for each text in texts
        for i = 1 to len(text)
            code = asc(mid(text, i, 1))
            if code >= 55296 and code <= 57343
                return true
            end if
        end for
    end for
    return false
end function

' Whether `name` is one of `names`, compared code point by code point (`=` ignores case).
function listedIn(name as string, names as object) as boolean
    for each other in names
        if len(other) = len(name)
            alike = true
            for i = 1 to len(name)
                if asc(mid(name, i, 1)) <> asc(mid(other, i, 1))
                    alike = false
                    exit for
                end if
            end for
            if alike
                return true
            end if
        end if
    end for
    return false
end function

' kid-hold-5.json (ADR-0019 addendum 2026-11-13): the rating of a known, rated series decides for its episodes. Six sections, read
' from the reference's vectors at test time (gen-vectors.js, RefKidHold5Cases), every row checked as KidHold5VectorCheck.kt checks
' it: the same builders, so a row is an episode (id 2) of the series (id showId()) unless its shape says otherwise.
function hold5Episode(row as object) as object
    return episodeOf(row.episode, showId(), row.episodeGenres, [])
end function

function hold5Series(row as object) as object
    return show(row.series, row.seriesGenres, [])
end function

sub kidHold5Vectors()
    cases = RefKidHold5Cases()
    rows = 0
    for each section in [cases.passesKidCeiling, cases.animatedFamily, cases.madeForKids, cases.seriesMadeForKids, cases.dropsFromGrownUp, cases.unchanged]
        rows = rows + section.count()
    end for
    isTrue("the vector has rows in every section", rows > 12)

    for each row in cases.passesKidCeiling
        isTrue(row.name + ": passesKidCeiling", passesCeiling(hold5Episode(row), hold5Series(row), row.ceiling) = row.passes)
    end for

    for each row in cases.animatedFamily
        entry = hold5Episode(row)
        ofSeries = hold5Series(row)
        if RulesStrEq(row.shape, "movie")
            entry = film(row.episode, row.episodeGenres, [])
            ofSeries = invalid
        end if
        isTrue(row.name + ": animatedFamily", signalOf(entry, ofSeries) = row.holds)
    end for

    for each row in cases.madeForKids
        isTrue(row.name + ": madeForKids", madeForKids(hold5Episode(row), hold5Series(row)) = row.madeForKids)
    end for

    for each row in cases.seriesMadeForKids
        isTrue(row.name + ": seriesMadeForKids", KidHoldIsSeriesMadeForKids(m.hold, hold5Series(row)) = row.madeForKids)
    end for

    for each row in cases.dropsFromGrownUp
        isTrue(row.name + ": dropsFromGrownUp", testGrownUpDrops(m.hold, hold5Episode(row), hold5Series(row)) = row.drops)
    end for

    for each row in cases.unchanged
        if RulesStrEq(row.shape, "movie")
            entry = film(row.rating, [], [])
        else if RulesStrEq(row.shape, "episodeNoSeriesId")
            entry = episodeOf(row.rating, invalid, [], [])
        else if RulesStrEq(row.shape, "episodeSeriesUnknown")
            entry = episodeOf(row.rating, showId(), [], [])
        else
            isTrue(row.name + ": the shape is known", false)
            entry = film(row.rating, [], [])
        end if
        isTrue(row.name + ": unchanged", passesCeiling(entry, invalid, row.ceiling) = row.passes)
    end for
end sub

' =====================================================================================================================
' KidHold7Test.kt (14): the moves up of kid-hold-7 (ADR-0029): #988 violence tags, #989 TV Tokyo, #990 the bump list, #1001 Horror.
' =====================================================================================================================

function tier7(rating as dynamic, genres as object, tags as object, studios as object) as string
    item = TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: rating, genres: genres, tags: tags, studios: studios })
    return KidHoldTierOf(m.hold, item, invalid)
end function

' A known series with provider ids (flat pairs) for the episode of showId().
function showWithIds(rating as dynamic, genres as object, tags as object, ids as object) as object
    result = PoolSeriesOf({ id: showId(), officialRating: rating, genres: genres, tags: tags, studios: [], providerIds: ids })
    if not result.ok or type(result.value) <> "roAssociativeArray"
        check("the test series builds", false)
        return {}
    end if
    return result.value
end function

function rensIds() as object
    return ["tvdb", "76088"]
end function

sub aViolenceHeavyTagMovesAPgOrGpFilmToTeen()
    for each tag in ["mass murder", "decapitation", "child-death", "Mass Murder", "CHILD-DEATH"]
        for each rating in ["PG", "GP", "TV-PG"]
            eqStr(rating + " " + tag, tier7(rating, [], [tag], []), "teen")
        end for
        eqStr("no tag", tier7("PG", [], [], []), "family")
    end for
end sub

sub plainMurderAndKillerDoNotBump()
    for each tag in ["murder", "killer", "serial killer", "mass", "death", "child"]
        eqStr("PG " + tag, tier7("PG", [], [tag], []), "family")
        eqStr("GP " + tag, tier7("GP", [], [tag], []), "family")
    end for
end sub

sub theViolenceTagsNeverSendATitleToAdultOnTheirOwnButAnExplicitTagStillDoes()
    eqStr("PG-13 mass murder", tier7("PG-13", [], ["mass murder"], []), "teen")
    eqStr("PG child-death and murder", tier7("PG", [], ["child-death", "murder"], []), "teen")
    eqStr("PG mass murder and nudity", tier7("PG", [], ["mass murder", "nudity"], []), "adult")
end sub

sub aSeriesTagMovesItsEpisodes()
    ep = episodeOf("", showId(), [], [])
    eqStr("a series tagged child-death", KidHoldTierOf(m.hold, ep, showTagged("TV-PG", ["child-death"])), "teen")
    eqStr("the same series untagged", KidHoldTierOf(m.hold, ep, showTagged("TV-PG", [])), "family")
end sub

' The kids rule is unchanged: a title that is kids on a kid rating and evidence stays kids.
sub aKidsTitleWithAFamilyVetoStaysKids()
    eqStr("G child-death, kids genre", tier7("G", ["Kids"], ["child-death"], []), "kids")
    eqStr("TV-Y7 kids and horror", tier7("TV-Y7", ["Kids", "Horror"], [], []), "kids")
    eqStr("PG child-death, kids genre", tier7("PG", ["Kids"], ["child-death"], []), "teen")
end sub

sub tvTokyoIsNotAKidStudioInAnySpelling()
    keys = StudioKeys2(KidHoldStudios())
    for each name in ["TV Tokyo", "TV Tokyo Corporation", "TVTokyo", "TV-Tokyo", "tv tokyo", "TV TOKYO"]
        nameKeys = StudioKeys2([name])
        isFalse(name + " is not a kid studio key", PoolNameSetHas(keys, nameKeys[0]))
        isFalse(name + " is not made for kids", madeForKids(film("TV-Y7", [], [name]), invalid))
    end for
    for each studio in KidHoldStudios()
        isFalse(studio + " has no Tokyo in it", instr(1, lcase(studio), "tokyo") > 0)
    end for
    eqStr("TV Tokyo with TV-Y7 is family", tier7("TV-Y7", [], [], ["TV Tokyo"]), "family")
end sub

sub aListedKidsSeriesIsFamily()
    ep = episodeOf("", showId(), [], [])
    listed = showWithIds("TV-Y7", ["Animation", "Family"], [], rensIds())
    eqStr("a listed series", KidHoldTierOf(m.hold, ep, listed), "family")
    eqStr("without ids it is kids", KidHoldTierOf(m.hold, ep, showWithIds("TV-Y7", ["Animation", "Family"], [], [])), "kids")
    for each ids in [["tmdb", "504"], ["imdb", "tt0101178"], ["imdb", "tt1", "tvdb", "76088"]]
        eqStr("ids " + FormatJson(ids), KidHoldTierOf(m.hold, ep, showWithIds("TV-Y7", ["Animation", "Family"], [], ids)), "family")
    end for
    isFalse("a kid channel does not admit it", KidHoldAdmits(m.hold, ep, listed))
    isTrue("a grown-up channel drops the unlisted one", testGrownUpDrops(m.hold, ep, showWithIds("TV-Y7", ["Animation", "Family"], [], [])))
    isFalse("and keeps the listed one", testGrownUpDrops(m.hold, ep, listed))
end sub

sub theListMatchesOnIdsNeverOnTheTitle()
    named = PoolSeriesOf({ id: showId(), name: "The Ren & Stimpy Show", officialRating: "TV-Y7", genres: ["Animation", "Family"], tags: [], studios: [] }).value
    ep = episodeOf("", showId(), [], [])
    eqStr("the title alone", KidHoldTierOf(m.hold, ep, named), "kids")
    ' The snapshot keeps an id only under an engine key, in lower case, exactly: none of these is the listed id.
    for each ids in [["tvdb", "504"], ["TVDB", "76088"], ["tvdb", " 76088"], ["x", "76088"]]
        eqStr("ids " + FormatJson(ids), KidHoldTierOf(m.hold, ep, showWithIds("TV-Y7", ["Animation", "Family"], [], ids)), "kids")
    end for
    ' ... and the list itself compares keys and ids by code point, so a hand-built series with a key spelled TVDB is not listed either.
    isFalse("an upper case key on a hand-built series", KidBumpListLists({ providerIds: ["TVDB", "76088"] }))
    isFalse("a padded id on a hand-built series", KidBumpListLists({ providerIds: ["tvdb", " 76088"] }))
    isTrue("the exact pair on a hand-built series", KidBumpListLists({ providerIds: ["tvdb", "76088"] }))
end sub

' The list moves kids to family and nothing else: Adult Party Cartoon is TV-MA, so a mis-scrape onto the 1991 ids leaves it adult. A listed id never
' lifts a title either: TV-14 stays teen, an unrated one stays adult.
sub theListCanNeverMoveATitleDown()
    ep = episodeOf("", showId(), [], [])
    eqStr("TV-MA with the listed ids", KidHoldTierOf(m.hold, ep, showWithIds("TV-MA", ["Animation", "Comedy"], [], rensIds())), "adult")
    eqStr("TV-14 with the listed ids", KidHoldTierOf(m.hold, ep, showWithIds("TV-14", ["Animation", "Comedy"], [], rensIds())), "teen")
    eqStr("unrated with the listed ids", KidHoldTierOf(m.hold, ep, showWithIds(invalid, ["Animation", "Comedy"], [], rensIds())), "adult")
    eqStr("explicit with the listed ids", KidHoldTierOf(m.hold, ep, showWithIds("TV-Y7", [], ["nudity"], rensIds())), "adult")
    real = showWithIds("TV-MA", ["Animation", "Comedy"], [], ["tvdb", "73287", "imdb", "tt0371475"])
    eqStr("the real Adult Party Cartoon ids", KidHoldTierOf(m.hold, ep, real), "adult")
    isFalse("they are not on the list", KidBumpListLists(real))
end sub

sub everyEntryHasAReasonAndIdsAndNoUnknownKeys()
    isTrue("there are entries", KidBumpListEntries().count() > 0)
    for each entry in KidBumpListEntries()
        isTrue("an entry has a reason", len(RatingTrimSpaces(entry.reason)) > 0)
        isTrue("an entry has ids: " + entry.reason, entry.ids.count() > 0 and entry.ids.count() mod 2 = 0)
        for i = 0 to entry.ids.count() - 2 step 2
            known = false
            for each engine in ProviderIdKeysEngine()
                if RulesStrEq(engine, entry.ids[i])
                    known = true
                end if
            end for
            isTrue("the key " + entry.ids[i] + " is an engine key", known)
            isTrue("the id of " + entry.ids[i] + " is not blank and has no padding", len(entry.ids[i + 1]) > 0 and RulesStrEq(entry.ids[i + 1], RatingTrimSpaces(entry.ids[i + 1])))
        end for
    end for
end sub

sub theFirstEntryIsTheRenAndStimpyShow()
    eqInt("one entry", KidBumpListEntries().count(), 1)
    entries = KidBumpListEntries()
    eqList("its ids", entries[0].ids, ["tvdb", "76088", "tmdb", "504", "imdb", "tt0101178"])
end sub

sub anUnknownSeriesOrAMovieIsNeverListed()
    isFalse("no series", KidBumpListLists(invalid))
    isFalse("a series with no ids", KidBumpListLists(showWithIds("TV-Y7", [], [], [])))
    eqStr("an episode of an unknown series is adult", KidHoldTierOf(m.hold, episodeOf("TV-Y7", showId(), ["Kids"], []), invalid), "adult")
end sub

sub horrorMovesAFamilyTitleToTeen()
    eqStr("PG horror", tier7("PG", ["Horror"], [], []), "teen")
    eqStr("GP horror and mystery", tier7("GP", ["Horror", "Mystery"], [], []), "teen")
    eqStr("TV-PG HORROR", tier7("TV-PG", ["HORROR"], [], []), "teen")
    eqStr("TV-Y horror", tier7("TV-Y", ["Horror"], [], []), "teen")
    ep = episodeOf("", showId(), [], [])
    eqStr("a series of horror", KidHoldTierOf(m.hold, ep, show("TV-PG", ["Horror"], [])), "teen")
end sub

sub thrillerMysteryAndAPlainAdventureStayFamily()
    eqStr("PG thriller", tier7("PG", ["Thriller"], [], []), "family")
    eqStr("PG mystery and thriller", tier7("PG", ["Mystery", "Thriller"], [], []), "family")
    eqStr("PG adventure", tier7("PG", ["Adventure"], [], []), "family")
    eqStr("PG horror comedy and scary", tier7("PG", ["Horror comedy", "Scary"], [], []), "family")
end sub

sub horrorNeverLowersATitleOrPassesAnExplicitOne()
    eqStr("PG-13 horror", tier7("PG-13", ["Horror"], [], []), "teen")
    eqStr("R horror", tier7("R", ["Horror"], [], []), "adult")
    eqStr("PG horror and nudity", tier7("PG", ["Horror"], ["nudity"], []), "adult")
    eqStr("unrated horror", tier7(invalid, ["Horror"], [], []), "adult")
end sub

' Horror was never an adult genre for kids: a kid-rated title with kids evidence stays kids (#1001).
sub aKidsHorrorTitleStaysKidsAndABumpedHorrorOneIsTeen()
    eqStr("G kids and horror", tier7("G", ["Kids", "Horror"], [], []), "kids")
    eqStr("a bumped horror series", KidHoldTierOf(m.hold, episodeOf("", showId(), [], []), showWithIds("TV-Y7", ["Kids", "Horror"], [], rensIds())), "teen")
end sub

function keepIds(raw as dynamic) as object
    return PoolSeriesOf({ id: idOf(1280), officialRating: "TV-Y7", genres: [], tags: [], studios: [], providerIds: raw })
end function

sub portTheSeriesProviderIdsAreCleanedAndNeverFailTheSeries()
    eqList("the engine keys, in the order given", keepIds(["tvdb", "76088", "tmdb", "504"]).value.providerIds, ["tvdb", "76088", "tmdb", "504"])
    eqList("another key is dropped", keepIds(["zap2it", "x", "imdb", "tt1"]).value.providerIds, ["imdb", "tt1"])
    eqList("a repeated key keeps the first", keepIds(["tvdb", "1", "tvdb", "2"]).value.providerIds, ["tvdb", "1"])
    eqList("an upper case key is dropped", keepIds(["TVDB", "76088"]).value.providerIds, [])
    eqList("a padded id is dropped", keepIds(["tvdb", " 76088"]).value.providerIds, [])
    eqList("a blank id is dropped", keepIds(["tvdb", ""]).value.providerIds, [])
    eqList("a semicolon is dropped", keepIds(["tvdb", "a;b"]).value.providerIds, [])
    eqList("an equals sign is dropped", keepIds(["tvdb", "a=b"]).value.providerIds, [])
    eqList("a non-ASCII id is dropped", keepIds(["tvdb", "caf" + chr(233)]).value.providerIds, [])
    eqList("a 64 character id is kept", keepIds(["tvdb", repeatText(64, "a")]).value.providerIds, ["tvdb", repeatText(64, "a")])
    eqList("a 65 character id is dropped", keepIds(["tvdb", repeatText(65, "a")]).value.providerIds, [])
    eqList("an id that is not text is dropped", keepIds(["tvdb", 76088]).value.providerIds, [])
    eqList("an odd count drops the last", keepIds(["tvdb", "1", "tmdb"]).value.providerIds, ["tvdb", "1"])
    for each odd in [invalid, "tvdb", 7, {}, [invalid]]
        result = keepIds(odd)
        isTrue("an odd providerIds does not fail the series", result.ok and type(result.value) = "roAssociativeArray")
        eqList("and keeps no ids", result.value.providerIds, [])
    end for
    isTrue("a series with no providerIds member", PoolSeriesOf({ id: idOf(1280), officialRating: invalid, genres: [], tags: [], studios: [] }).value.providerIds.count() = 0)
end sub

sub portTheBumpListFailsClosedOnWhatItCannotRead()
    ep = episodeOf("", showId(), [], [])
    for each odd in [invalid, "tvdb", 7, {}]
        broken = showWithIds("TV-Y7", ["Animation", "Family"], [], [])
        broken.providerIds = odd
        isFalse("providerIds " + labelOf(odd) + " lists nothing", KidBumpListLists(broken))
        eqStr("and the tier is not lifted by it", KidHoldTierOf(m.hold, ep, broken), "kids")
    end for
    isFalse("pairs that are not text", KidBumpListLists({ providerIds: [7, 7, invalid, invalid] }))
    isFalse("an odd count", KidBumpListLists({ providerIds: ["tvdb"] }))
    isFalse("a series that is not an object", KidBumpListLists(7))
end sub

' =====================================================================================================================
' RatingMapTest.kt (3) and ApprovedIsUnratedTest.kt (3 here; the leftovers case is in tests/lineup.test.brs): the US-first rating map and Approved as unrated (kid-hold-6, ADR-0028, #987).
' =====================================================================================================================

' TV and PG are also ISO country codes (Tuvalu, Papua New Guinea): the US names are read first, whole.
sub tv14IsNeverReadAsACountryCode()
    eqInt("TV-14", RatingMapLevelOf("TV-14"), 4)
    eqInt("tv-14-v", RatingMapLevelOf("tv-14-v"), 4)
    eqInt("TV-14/TV-MA", RatingMapLevelOf("TV-14/TV-MA"), 6)
    eqInt("PG-13", RatingMapLevelOf("PG-13"), 3)
end sub

sub aUsLadderNameMapsToItsRulesLadderRankExceptApproved()
    ladder = RatingLadder()
    names = 0
    for i = 0 to ladder.count() - 3 step 3
        name = ladder[i + 1]
        if RulesStrEq(name, "Approved")
            eqInt("Approved", RatingMapLevelOf(name), -1)
        else
            names = names + 1
            eqInt(name, RatingMapLevelOf(name), ladder[i + 2])
        end if
    end for
    isTrue("the ladder names were read", names > 10)
    eqInt("the shared ladder has eight levels", 8, ladder[ladder.count() - 1] + 1)
end sub

function approvedItems() as object
    return [rawFilm(1, "Approved", [], []), rawFilm(2, "Passed", [], []), rawFilm(3, "G", [], []), rawFilm(4, "PG-13", [], [])]
end function

function approvedIds(policy as string, ceiling as dynamic) as object
    return numbersOf(evaluate(rulesOf("", ceiling), snapshotOf(approvedItems(), []), policy))
end function

sub approvedAndPassedFailAGAndAPg13CeilingOnACustomChannel()
    eqNumbers("custom G", approvedIds(PoolPolicyCustom(), "G"), [3])
    eqNumbers("custom PG-13", approvedIds(PoolPolicyCustom(), "PG-13"), [3, 4])
    eqNumbers("grown-up PG-13", approvedIds(PoolPolicyGrownUp(), "PG-13"), [3, 4])
end sub

sub withNoCeilingEverythingStillPasses()
    eqNumbers("custom, no ceiling", approvedIds(PoolPolicyCustom(), invalid), [1, 2, 3, 4])
end sub

' The rules-format reference (rating.json, the pool vectors) keeps rule 4: Approved ranks with G there.
sub theOpenReferenceIsUnchanged()
    eqNumbers("open G", approvedIds(PoolPolicyOpen(), "G"), [1, 3])
end sub

' =====================================================================================================================
' This port's own cases for the tiers: fail closed, no property lookups on untrusted text, a bound on a long rating.
' =====================================================================================================================

sub portTheRatingMapReadsOnlyText()
    for each value in [invalid, 7, 7.5, true, [], {}]
        eqInt("a value that is not text", RatingMapLevelOf(value), -1)
    end for
    eqInt("an empty rating", RatingMapLevelOf(""), -1)
    eqInt("spaces only", RatingMapLevelOf("    "), -1)
    for each r in ["NR", "Not Rated", "unrated", "Passed", " approved "]
        eqInt("unrated spelling " + r, RatingMapLevelOf(r), -1)
    end for
    eqInt("Rated PG", RatingMapLevelOf("Rated PG"), 2)
    eqInt("an en dash", RatingMapLevelOf("TV" + chr(8211) + "14"), 4)
    eqInt("GP is PG", RatingMapLevelOf("GP"), 2)
    eqInt("PG13 is PG-13", RatingMapLevelOf("PG13"), 3)
    eqInt("XXX is X", RatingMapLevelOf("XXX"), 7)
    eqInt("C and M are 16", RatingMapLevelOf("c"), 5)
    eqInt("M", RatingMapLevelOf("M"), 5)
    eqInt("A is adult", RatingMapLevelOf("A"), 6)
    eqInt("a bare age is family at least", RatingMapLevelOf("6"), 2)
    eqInt("a bare age with a plus", RatingMapLevelOf("12+"), 3)
    eqInt("an age above 17 is 18", RatingMapLevelOf("99"), 6)
    eqInt("three digits are not an age", RatingMapLevelOf("123"), -1)
    eqInt("a list takes its highest level", RatingMapLevelOf("PG/12/R"), 5)
    eqInt("a list with an unknown part is unknown", RatingMapLevelOf("PG/Bogus"), -1)
    eqInt("a list with an empty part is unknown", RatingMapLevelOf("PG//R"), -1)
    eqInt("Approved in a list is unknown", RatingMapLevelOf("PG/Approved"), -1)
    eqInt("Approved first in a list is unknown", RatingMapLevelOf("Approved/G"), -1)
    eqInt("a trailing separator leaves an empty part", RatingMapLevelOf("G/"), -1)
    eqInt("a leading separator leaves an empty part", RatingMapLevelOf("/G"), -1)
    eqInt("a lone separator", RatingMapLevelOf("/"), -1)
end sub

' Approved is unrated whatever follows it: no suffix, descriptor group or list part can make it a kid level (rank 0). The ladder reads no descriptor
' for Approved, and the map excludes it by its ladder name besides the exact spelling.
sub portApprovedWithASuffixIsNeverAKidLevel()
    for each r in ["Approved", "APPROVED", " approved ", "Approved-X", "APPROVED-V", "Approved-DLSV", "Approved (PCA 1234)", "Approved 1234", "Rated Approved", "Approved/Approved", "TV-PG/Approved", "Approved/TV-Y", "G/Approved", "Approved+", "Approved" + chr(8211) + "X"]
        eqInt("[" + r + "]", RatingMapLevelOf(r), -1)
        isTrue("[" + r + "] is not a kid level in the facts", RatingFactsOf(r).level < 0)
    end for
    isNone("KidHoldRank", KidHoldRank("Approved-X"))
end sub

' A rating comes from the server and may be any length: a longer one than any real rating is unknown (adult) at once, and costs no quadratic
' scan (RatingMapMaxChars; a deliberate difference from the reference, which has no bound).
sub portAVeryLongRatingIsUnknownAndCheap()
    long = repeatText(200000, "PG/")
    clock = CreateObject("roTimespan")
    level = RatingMapLevelOf(long)
    ms = clock.TotalMilliseconds()
    eqInt("a 600,000 character list", level, -1)
    isTrue("read in well under a second (" + RulesNumberOf(ms) + " ms)", ms < 5000)
    ' RatingTrimSpaces is a binary search over whole-piece comparisons (Rating.bs), so a rating padded with a huge run of U+0020 is read in linear time.
    padded = repeatText(200000, " ") + "G" + repeatText(200000, " ")
    clock2 = CreateObject("roTimespan")
    eqInt("a rating padded with 400,000 spaces", RatingMapLevelOf(padded), 0)
    paddedMs = clock2.TotalMilliseconds()
    isTrue("read in well under 10 seconds (" + RulesNumberOf(paddedMs) + " ms)", paddedMs < 10000)
    eqInt("spaces only, 400,000 of them", RatingMapLevelOf(repeatText(400000, " ")), -1)
    eqInt("the bound is 128", RatingMapMaxChars(), 128)
    ' A valid list of exactly 128 characters once cleaned is read; one of 129 is unknown (adult), though every part of it is valid.
    atLimit = repeatText(62, "G/") + "G/PG"
    eqInt("the 128 character list has 128 characters", len(atLimit), 128)
    eqInt("a valid rating of exactly 128 characters is read", RatingMapLevelOf(atLimit), 2)
    eqInt("with U+0020 padding outside the 128", RatingMapLevelOf("   " + atLimit + "   "), 2)
    over = repeatText(62, "G/") + "G/G/G"
    eqInt("the 129 character list has 129 characters", len(over), 129)
    eqInt("a valid rating of 129 characters is unknown", RatingMapLevelOf(over), -1)
    eqInt("the same without the extra part is read", RatingMapLevelOf(repeatText(62, "G/") + "G/G"), 0)
    eqInt("a list that fits", RatingMapLevelOf(repeatText(20, "G/") + "R"), 5)
end sub

sub portAnUnknownOrMissingRatingIsAdultWhateverElseTheTitleSays()
    hold = m.hold
    for each rating in [invalid, "", "NR", "Approved", "Bogus", "AU-MA16+", "12Q"]
        kids = TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: rating, genres: ["Kids", "Family", "Animation"], tags: [], studios: ["Pixar"] })
        eqStr("tier of " + labelOf(rating) + " with kids names", KidHoldTierOf(hold, kids, invalid), "adult")
        isFalse("not admitted by a kid channel: " + labelOf(rating), KidHoldAdmits(hold, kids, invalid))
        isFalse("not dropped by a grown-up channel: " + labelOf(rating), testGrownUpDrops(hold, kids, invalid))
    end for
    ' An item that carries no facts at all (a hand-built value) is adult too, never kids.
    eqStr("a hand-built item", KidHoldTierOf(hold, { isEpisode: false, seriesId: invalid, foldedGenres: ["kids"], foldedTags: [], foldedStudios2: [] }, invalid), "adult")
    eqStr("a hand-built episode of an unknown series", KidHoldTierOf(hold, { isEpisode: true, seriesId: showId(), foldedGenres: ["kids"], foldedTags: [], foldedStudios2: [] }, invalid), "adult")
    eqStr("a series that is not an object", KidHoldTierOf(hold, episodeOf("G", showId(), ["Kids"], []), 7), "adult")
    ' A name list that is missing is never "no veto": an item or a hold without its lists is adult.
    noTags = { isEpisode: false, seriesId: invalid, ratingFacts: RatingFactsOf("G"), foldedGenres: ["kids"], foldedStudios2: [], tidyGenres: ["kids"] }
    eqStr("an item with no folded tags", KidHoldTierOf(hold, noTags, invalid), "adult")
    noGenres = { isEpisode: false, seriesId: invalid, ratingFacts: RatingFactsOf("G"), foldedTags: [], foldedStudios2: [], tidyTags: [] }
    eqStr("an item with no folded genres", KidHoldTierOf(hold, noGenres, invalid), "adult")
    full = { isEpisode: false, seriesId: invalid, ratingFacts: RatingFactsOf("G"), foldedGenres: ["kids"], foldedTags: [], foldedStudios2: [], tidyGenres: ["kids"], tidyTags: [] }
    eqStr("the same item with its lists is kids", KidHoldTierOf(hold, full, invalid), "kids")
    for each key in ["genres", "studios", "explicitTags", "adultGenres", "goreTags"]
        broken = {}
        for each k in hold
            broken[k] = hold[k]
        end for
        broken[key] = "not a list"
        eqStr("a hold whose " + key + " is not a list", KidHoldTierOf(broken, full, invalid), "adult")
    end for
    eqStr("a hold that is empty", KidHoldTierOf({}, full, invalid), "adult")
    seriesNoTags = { ratingFacts: RatingFactsOf("TV-Y7"), foldedGenres: [], foldedStudios2: [] }
    eqStr("a known series with no folded tags", KidHoldTierOf(hold, episodeOf("TV-Y7", showId(), ["Kids"], []), seriesNoTags), "adult")
end sub

' grown-up-hold-9: the evaluator that builds channels applies the tier limit of a young ceiling. PG horror and PG gore are teen.
sub portTheEvaluatorFollowsTheTierLimitOfAYoungCeiling()
    plain = rawFilm(1, "PG", ["Drama"], [])
    horror = rawFilm(2, "PG", ["Horror"], [])
    gore = rawFilm(3, "PG", [], [])
    gore.tags = ["gore"]
    snap = snapshotOf([plain, horror, gore], [])
    for each policy in [PoolPolicyCustom(), PoolPolicyGrownUp()]
        family = evaluate(rulesOf("", "PG"), snap, policy)
        eqNumbers("PG ceiling, " + policy, numbersOf(family), [1])
        eqInt("PG ceiling blocks two, " + policy, family.counts.blockedByCeiling, 2)
        eqNumbers("TV-14 ceiling, " + policy, numbersOf(evaluate(rulesOf("", "TV-14"), snap, policy)), [1, 2, 3])
    end for
end sub

' grown-up-hold-16 (ADR-0028): under a ceiling a known, rated series' rating alone decides for its episodes, in both directions.
sub portTheSeriesRatingAloneDecidesUnderACeiling()
    mild = idOf(901)
    strong = idOf(902)
    episodes = [rawEpisode(1, mild, "TV-MA", []), rawEpisode(2, strong, "TV-PG", [])]
    snap = snapshotOf(episodes, [rawSeries(mild, "TV-PG", ["Drama"], []), rawSeries(strong, "TV-MA", ["Drama"], [])])
    for each policy in [PoolPolicyCustom(), PoolPolicyGrownUp()]
        family = evaluate(rulesOf("", "TV-PG"), snap, policy)
        eqNumbers("series rating decides, " + policy, numbersOf(family), [1])
    end for
end sub

' grown-up-hold-16: a grown-up pool drops an explicit title even with no ceiling.
sub portTheEvaluatorDropsExplicitFromGrownUp()
    rated = rawFilm(2, "XXX", ["Drama"], [])
    tagged = rawFilm(3, "R", ["Drama"], [])
    tagged.tags = ["x-rated"]
    snap = snapshotOf([rawFilm(1, "R", ["Drama"], []), rated, tagged], [])
    eqNumbers("grown-up, no ceiling", numbersOf(evaluate(rulesOf("", invalid), snap, PoolPolicyGrownUp())), [1])
    eqNumbers("custom, no ceiling", numbersOf(evaluate(rulesOf("", invalid), snap, PoolPolicyCustom())), [1, 2, 3])
end sub

function adultOrExplicit(name as string, explicitNames as object) as string
    for each candidate in explicitNames
        if RulesStrEq(candidate, name)
            return "explicit"
        end if
    end for
    return "adult"
end function

sub portTheVetoTagsAndGenresSendATitleUpEvenWithKidsEvidence()
    hold = m.hold
    base = film("G", ["Kids"], [])
    eqStr("the control", KidHoldTierOf(hold, base, invalid), "kids")
    for each tag in KidHoldExplicitTags()
        item = TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: "G", genres: ["Kids"], tags: [tag], studios: [] })
        eqStr("adult tag " + tag, KidHoldTierOf(hold, item, invalid), adultOrExplicit(tag, KidHoldExplicitTierTags()))
    end for
    for each genre in KidHoldAdultGenres()
        item = TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: "G", genres: ["Kids", genre], tags: [], studios: [] })
        eqStr("adult genre " + genre, KidHoldTierOf(hold, item, invalid), adultOrExplicit(genre, KidHoldExplicitTierGenres()))
    end for
    for each tag in KidHoldGoreTags()
        item = TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: "G", genres: ["Kids"], tags: [tag], studios: [] })
        eqStr("gore tag " + tag + " keeps it out of kids", KidHoldTierOf(hold, item, invalid), "teen")
    end for
    ' A veto on the series counts for its episode.
    veto = showTagged("TV-Y7", ["nudity"])
    eqStr("a veto tag on the series", KidHoldTierOf(hold, episodeOf("TV-Y7", showId(), ["Kids"], []), veto), "adult")
    ' Input noise does not hide a veto (kid-hold-9): the name is tidied before the match.
    near = TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: "G", genres: ["Kids"], tags: ["nudity "], studios: [] })
    eqStr("a padded veto tag is the tag", KidHoldTierOf(hold, near, invalid), "adult")
    upper = TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: "G", genres: ["Kids"], tags: ["NUDITY"], studios: [] })
    eqStr("case is folded", KidHoldTierOf(hold, upper, invalid), "adult")
end sub

sub portTheApprovedRuleAndThePolicyAreFailClosed()
    isFalse("open reads Approved at rank 0", PoolPolicyApprovedIsUnrated(PoolPolicyOpen()))
    for each policy in [PoolPolicyCustom(), PoolPolicyKidsOnly(), PoolPolicyGrownUp()]
        isTrue("Approved is unrated under " + policy, PoolPolicyApprovedIsUnrated(policy))
    end for
    isTrue("an unknown policy is never the looser reading", PoolPolicyApprovedIsUnrated("Open"))
    isTrue("a policy that is not text is never the looser reading", PoolPolicyApprovedIsUnrated(invalid))
    isTrue("custom is a policy", PoolPolicyKnown(PoolPolicyCustom()))
    isFalse("Custom in the wrong case is not", PoolPolicyKnown("Custom"))
    ' Approved on the series of an episode, with a blank own rating, fails a ceiling too.
    ep = TestItemOf({ id: idOf(2), kind: "episode", libraryId: libId(), seriesId: showId(), officialRating: "", genres: [], tags: [], studios: [] })
    isFalse("an episode of an Approved series, custom", PoolPassesCeiling(ep, show("Approved", [], []), "PG-13", true))
    isTrue("the same under open", PoolPassesCeiling(ep, show("Approved", [], []), "PG-13", false))
    own = TestItemOf({ id: idOf(2), kind: "episode", libraryId: libId(), seriesId: showId(), officialRating: "Approved", genres: [], tags: [], studios: [] })
    isTrue("an Approved episode of a G series (the series decides), custom", PoolPassesCeiling(own, show("G", [], []), "PG-13", true))
    isFalse("an Approved series over a G episode, custom", PoolPassesCeiling(episodeOf("G", showId(), [], []), show("Approved", [], []), "PG-13", true))
    isTrue("a G episode of a G series, custom", PoolPassesCeiling(episodeOf("G", showId(), [], []), show("G", [], []), "PG-13", true))
    isFalse("an item with no facts passes no app ceiling", PoolPassesCeiling({ isEpisode: false, seriesId: invalid }, invalid, "R", true))
end sub

sub portTheRatingFactsCarryTheLevel()
    eqInt("no rating", RatingFactsOf(invalid).level, -1)
    eqInt("G", RatingFactsOf("G").level, 0)
    eqInt("TV-Y7", RatingFactsOf("TV-Y7").level, 1)
    eqInt("Approved", RatingFactsOf("Approved").level, -1)
    eqInt("not text", RatingFactsOf(7).level, -1)
    eqInt("a hand-built item with no facts", RatingFactsOfEntry({}).level, -1)
end sub

'' The `passesKidCeiling` and `customCeiling` rows of the reference's kid-hold-6 to 15 vector files at REFERENCE_COMMIT_NEXT
' (gen-ratings.js, generateTierRows; their tier and rating-map rows run in sections 4n9d and 4n9e). Where a later file supersedes a
' row, the newer answer is given here (the superseding rows are in Fire's KidHold10VectorFile.kt, KidHold13VectorFile.kt and
' ADR-0028): kid-hold-10 makes a bare 6 level 2, and grown-up-hold-16 (ADR-0028, owner decision 2026-12-01: no second
' check of the episode's own rating) lets the series rating alone decide.
sub ceilingVectors()
    newer = {
        "6 bare 6 under TV-Y7": false,
        "6 Approved episode of a G series, PG-13 ceiling, custom": true,
        ' kid-hold-13 reads FSK and BBFC ratings, which were unknown in kid-hold-11.
        "11 unknown FSK 16 movie, R ceiling, grown-up": true,
        "11 unknown 12A movie, TV-14 ceiling, custom": true,
        "11 DE-12/FSK 16 list movie, R ceiling, grown-up (an unknown part is unknown)": true
    }
    newer.setModeCaseSensitive()
    moved = 0
    eqInt("the reference's kid ceiling rows", RefKidCeilingRows().count(), 29)
    eqInt("the reference's custom ceiling rows", RefCustomCeilingRows().count(), 73)
    for each row in RefKidCeilingRows()
        want = row.passes
        if newer.doesExist(row.from + " " + row.name)
            want = newer[row.from + " " + row.name]
            moved = moved + 1
        end if
        entry = TestItemOf({ id: idOf(1), kind: "movie", libraryId: libId(), officialRating: row.rating, genres: ["Kids"], tags: [], studios: [] })
        isTrue("kid-hold-" + row.from + " passesKidCeiling: " + row.name, passesCeiling(entry, invalid, row.ceiling) = want)
    end for
    for each row in RefCustomCeilingRows()
        want = row.passes
        if newer.doesExist(row.from + " " + row.name)
            want = newer[row.from + " " + row.name]
            moved = moved + 1
        end if
        isTrue("kid-hold-" + row.from + " customCeiling: " + row.name, customCeilingPasses(row) = want)
    end for
    eqInt("every superseded row is still in the reference", moved, 5)
end sub

' The row's item alone in a snapshot, through the evaluator under the row's policy and ceiling.
function customCeilingPasses(row as object) as boolean
    policy = PoolPolicyOpen()
    if RulesStrEq(row.policy, "custom")
        policy = PoolPolicyCustom()
    else if RulesStrEq(row.policy, "grownUp")
        policy = PoolPolicyGrownUp()
    end if
    if RulesStrEq(row.shape, "episode")
        snap = snapshotOf([rawEpisode(2, showId(), row.rating, [])], [rawSeries(showId(), row.seriesRating, [], [])])
    else
        snap = snapshotOf([rawFilm(2, row.rating, [], [])], [])
    end if
    pool = evaluate(rulesOf("", row.ceiling), snap, policy)
    return pool.items.count() > 0
end function

function testGrownUpDrops(hold as object, entry as object, series as dynamic) as boolean
    return GrownUpDrops(KidHoldTierOf(hold, entry, series))
end function

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}
    m.hold = KidHoldNew()

    kid = "KidHoldTest"
    grown = "PoolEvaluatorGrownUpHoldTest"
    policy = "PoolEvaluatorTest"
    animated = "AnimatedFamilySignalTest"
    own = "Port"
    vectors = "KidHold4Vectors"
    vectors5 = "KidHold5Vectors"
    vectors6 = "KidHold6Vectors"
    ratingMapGroup = "RatingMapTest"
    approvedGroup = "ApprovedIsUnratedTest"
    kid7 = "KidHold7Test"
    for each group in [kid, grown, policy, animated, own, vectors, vectors5, vectors6, ratingMapGroup, approvedGroup, kid7]
        m.tests[group] = 0
    end for

    begin(own, "oneMapOfTiersServesEveryPolicy") : oneMapOfTiersServesEveryPolicy()
    begin(own, "aMissingNameListIsAdult") : aMissingNameListIsAdult()
    begin(kid, "kidRankPutsEachServerSpellingOnItsLevel") : kidRankPutsEachServerSpellingOnItsLevel()
    begin(kid, "kidRankReadsAnythingElseAsUnrated") : kidRankReadsAnythingElseAsUnrated()
    begin(kid, "aMovieMustHaveAKidTierAtOrBelowTheCeiling") : aMovieMustHaveAKidTierAtOrBelowTheCeiling()
    begin(kid, "anEpisodeWithNoOwnRatingTakesItsKnownSeries") : anEpisodeWithNoOwnRatingTakesItsKnownSeries()
    begin(kid, "aKnownSeriesWithARatingMustPassWhateverTheEpisodeSays") : aKnownSeriesWithARatingMustPassWhateverTheEpisodeSays()
    begin(kid, "anEpisodeWhoseSeriesIsMissingFromTheSnapshotIsHeldOut") : anEpisodeWhoseSeriesIsMissingFromTheSnapshotIsHeldOut()
    begin(kid, "anEpisodeWithNoSeriesIdIsCheckedOnItsOwnRating") : anEpisodeWithNoSeriesIdIsCheckedOnItsOwnRating()
    begin(kid, "theCeilingIsCappedAtTvY7") : theCeilingIsCappedAtTvY7()
    begin(kid, "aKidsGenreOnTheItemMakesItMadeForKids") : aKidsGenreOnTheItemMakesItMadeForKids()
    begin(kid, "familyIsNotAKidsGenreAndAKidsTagCountsOnlyNextToAKidRating") : familyIsNotAKidsGenreAndAKidsTagCountsOnlyNextToAKidRating()
    begin(kid, "aKidStudioInAnySpellingCaseMakesItMadeForKids") : aKidStudioInAnySpellingCaseMakesItMadeForKids()
    begin(kid, "anEpisodeTakesAKnownSeriesGenreOrStudio") : anEpisodeTakesAKnownSeriesGenreOrStudio()
    begin(kid, "anEpisodeWhoseSeriesIsMissingMatchesOnItsOwnNamesOnly") : anEpisodeWhoseSeriesIsMissingMatchesOnItsOwnNamesOnly()
    begin(kid, "aChildrensRatingWithOnlyAThemeGenreIsNotMadeForKids") : aChildrensRatingWithOnlyAThemeGenreIsNotMadeForKids()
    begin(kid, "aGeneralAudienceRatingAloneIsNotMadeForKids") : aGeneralAudienceRatingAloneIsNotMadeForKids()
    begin(kid, "anEpisodeTakesAKidsTagFromItsKnownSeriesNextToAKidRating") : anEpisodeTakesAKidsTagFromItsKnownSeriesNextToAKidRating()
    begin(kid, "aMissingSeriesContributesNoRating") : aMissingSeriesContributesNoRating()
    begin(kid, "anAnimationStudioMakesItMadeForKidsExceptTheOneLeftOff") : anAnimationStudioMakesItMadeForKidsExceptTheOneLeftOff()
    begin(kid, "aStudioWithEmbeddedControlOrFormatCharactersStillMatchesItsListedStudio") : aStudioWithEmbeddedControlOrFormatCharactersStillMatchesItsListedStudio()
    begin(kid, "spacingBetweenWordsDoesNotMatter") : spacingBetweenWordsDoesNotMatter()
    begin(kid, "aStudioNameOfOnlyFormatCharactersMatchesNothing") : aStudioNameOfOnlyFormatCharactersMatchesNothing()
    begin(kid, "anAnimatedFamilyGFilmIsMadeForKids") : anAnimatedFamilyGFilmIsMadeForKids()
    begin(kid, "anAnimatedFamilyTvGEpisodeTakesItsSeriesGenres") : anAnimatedFamilyTvGEpisodeTakesItsSeriesGenres()
    begin(kid, "anAnimatedFamilyEpisodeInAGrownUpRatedSeriesIsNot") : anAnimatedFamilyEpisodeInAGrownUpRatedSeriesIsNot()
    begin(kid, "anAnimatedFamilyEpisodeInAKidRatedSeriesIsMadeForKidsWhateverItsOwnRating") : anAnimatedFamilyEpisodeInAKidRatedSeriesIsMadeForKidsWhateverItsOwnRating()
    begin(kid, "anUnratedAnimatedFamilyFilmIsMadeForKidsButFailsEveryCeiling") : anUnratedAnimatedFamilyFilmIsMadeForKidsButFailsEveryCeiling()
    begin(kid, "anAnimatedFamilyPg13FilmIsNot") : anAnimatedFamilyPg13FilmIsNot()
    begin(kid, "aLiveActionFamilyGFilmIsNot") : aLiveActionFamilyGFilmIsNot()
    begin(kid, "animatedWithoutFamilyIsNot") : animatedWithoutFamilyIsNot()
    begin(kid, "seriesLevelMatchesTheSameLists") : seriesLevelMatchesTheSameLists()
    begin(kid, "theVersionIsKidHoldFifteen") : theVersionIsKidHoldFifteen()
    begin(kid, "theManifestIsFrozenUnderItsVersionName") : theManifestIsFrozenUnderItsVersionName()
    begin(kid, "theStudioListIsFrozenUnderItsVersionName") : theStudioListIsFrozenUnderItsVersionName()
    begin(kid, "theAnimationStudiosFollowTheChannelAndLabelStudios") : theAnimationStudiosFollowTheChannelAndLabelStudios()
    begin(kid, "theChildrensRatingIsNoLongerFrozenEvidence") : theChildrensRatingIsNoLongerFrozenEvidence()
    begin(kid, "aChildrensRatingAloneIsNotMadeForKids") : aChildrensRatingAloneIsNotMadeForKids()
    begin(kid, "theAnimatedFamilyListsAreFrozenUnderBothHoldVersions") : theAnimatedFamilyListsAreFrozenUnderBothHoldVersions()
    begin(kid, "theHoldVersionNamesMoveTogether") : theHoldVersionNamesMoveTogether()
    begin(kid, "theGrownUpGateIsPinnedUnderBothHoldVersions") : theGrownUpGateIsPinnedUnderBothHoldVersions()
    begin(kid, "theUnratedSpellingsTrimAllWhitespace") : theUnratedSpellingsTrimAllWhitespace()
    begin(kid, "aKidsChoiceNeverLetsThroughWhatTheStoredCeilingHeldBack") : aKidsChoiceNeverLetsThroughWhatTheStoredCeilingHeldBack()
    begin(kid, "everyCeilingChoiceLetsThroughExactlyTheRatingsUpToIt") : everyCeilingChoiceLetsThroughExactlyTheRatingsUpToIt()
    begin(kid, "aKnownRatedSeriesDecidesForItsEpisodes") : aKnownRatedSeriesDecidesForItsEpisodes()
    begin(kid, "aKnownSeriesWithNoRatingFallsBackToTheEpisode") : aKnownSeriesWithNoRatingFallsBackToTheEpisode()
    begin(kid, "theGrownUpHoldDropsOffRatedEpisodesOfAKidsSeries") : theGrownUpHoldDropsOffRatedEpisodesOfAKidsSeries()
    begin(kid, "theAnimatedFamilySignalTakesTheSeriesRatingWhenPresent") : theAnimatedFamilySignalTakesTheSeriesRatingWhenPresent()
    begin(kid, "aSeriesRatingIsAbsentOnlyWhenNullOrEmptyAfterTrimmingSpaces") : aSeriesRatingIsAbsentOnlyWhenNullOrEmptyAfterTrimmingSpaces()
    begin(kid, "aSeriesRatingOfOtherWhitespaceIsPresentSoItFailsTheKidCeiling") : aSeriesRatingOfOtherWhitespaceIsPresentSoItFailsTheKidCeiling()

    begin(animated, "aRatingOfOnlyANoBreakSpaceIsBlankSoTheEpisodeFallsBackToItsSeriesRating") : aRatingOfOnlyANoBreakSpaceIsBlankSoTheEpisodeFallsBackToItsSeriesRating()
    begin(animated, "aRatingOfOnlyANoBreakSpaceIsPresentSoItFailsTheSignal") : aRatingOfOnlyANoBreakSpaceIsPresentSoItFailsTheSignal()
    begin(animated, "anUnratedSpellingPaddedWithANoBreakSpaceTrimsToUnrated") : anUnratedSpellingPaddedWithANoBreakSpaceTrimsToUnrated()
    begin(animated, "U+200B is not whitespace: a rating of it is neither blank nor unrated") : uTwoHundredBIsNotWhitespaceARatingOfItIsNeitherBlankNorUnrated()

    begin(grown, "aGRatedAnimatedFamilyFilmIsDroppedFromGrownUpAndKeptByAKidPool") : aGRatedAnimatedFamilyFilmIsDroppedFromGrownUpAndKeptByAKidPool()
    begin(grown, "anUnratedAnimatedFamilyFilmIsKeptByGrownUpAndHeldOutOfAKidPool") : anUnratedAnimatedFamilyFilmIsKeptByGrownUpAndHeldOutOfAKidPool()
    begin(grown, "aKidStudioFilmRatedTvPgIsKeptByGrownUp") : aKidStudioFilmRatedTvPgIsKeptByGrownUp()
    begin(grown, "aKidStudioFilmRatedPgIsFamilyAndKeptByGrownUp") : aKidStudioFilmRatedPgIsFamilyAndKeptByGrownUp()
    begin(grown, "aKidStudioFilmRatedGIsDroppedFromGrownUp") : aKidStudioFilmRatedGIsDroppedFromGrownUp()
    begin(grown, "aKidStudioSpelledWithAHangulFillerIsDroppedFromGrownUpAtG") : aKidStudioSpelledWithAHangulFillerIsDroppedFromGrownUpAtG()
    begin(grown, "aKidStudioSeriesRatedTv14WithTv14EpisodesIsKeptByGrownUp") : aKidStudioSeriesRatedTv14WithTv14EpisodesIsKeptByGrownUp()
    begin(grown, "aKidsGenreFilmRatedAboveTheKidCeilingIsKeptByGrownUp") : aKidsGenreFilmRatedAboveTheKidCeilingIsKeptByGrownUp()
    begin(grown, "grownUpKeepsALiveActionFamilyPgFilm") : grownUpKeepsALiveActionFamilyPgFilm()
    begin(grown, "anEpisodeWhoseSeriesIsMissingFromTheSnapshotIsDroppedWithNoCeiling") : anEpisodeWhoseSeriesIsMissingFromTheSnapshotIsDroppedWithNoCeiling()
    begin(grown, "madeForKidsOutCountsOnlyWhatIsDropped") : madeForKidsOutCountsOnlyWhatIsDropped()
    begin(grown, "dropsFromGrownUpIsMadeForKidsAndWithinTheWidestKidCeiling") : dropsFromGrownUpIsMadeForKidsAndWithinTheWidestKidCeiling()

    begin(policy, "anUnheldEvaluationIsTodaysPoolWithNothingHeldOut") : anUnheldEvaluationIsTodaysPoolWithNothingHeldOut()
    begin(policy, "theLadderIsUnchangedWhenNotHeld") : theLadderIsUnchangedWhenNotHeld()
    begin(policy, "aHeldPgChannelKeepsOnlyTheKidsTierUnderTheKidTable") : aHeldPgChannelKeepsOnlyTheKidsTierUnderTheKidTable()
    begin(policy, "anEpisodeOfAMissingSeriesThatFailsTheGateIsHeldOutNotCountedUnknown") : anEpisodeOfAMissingSeriesThatFailsTheGateIsHeldOutNotCountedUnknown()
    begin(policy, "anEpisodeOfAMissingSeriesIsAdultEvenWithKidsNamesSoItIsHeldOut") : anEpisodeOfAMissingSeriesIsAdultEvenWithKidsNamesSoItIsHeldOut()
    begin(policy, "exclusionsComeBeforeTheHold") : exclusionsComeBeforeTheHold()
    begin(policy, "aHeldPoolsCountsAddUpToWhatMatched") : aHeldPoolsCountsAddUpToWhatMatched()
    begin(policy, "aGrownUpPoolDropsAnItemRatedTvYAndCountsItApart") : aGrownUpPoolDropsAnItemRatedTvYAndCountsItApart()
    begin(policy, "aGrownUpPoolDropsAnEpisodeWhoseSeriesIsChildrensEvenWhenTheEpisodeIsOverTheKidCeiling") : aGrownUpPoolDropsAnEpisodeWhoseSeriesIsChildrensEvenWhenTheEpisodeIsOverTheKidCeiling()
    begin(policy, "aGrownUpPoolKeepsPgTvPgAndUnratedItems") : aGrownUpPoolKeepsPgTvPgAndUnratedItems()
    begin(policy, "aGrownUpPoolStillAppliesTheLadderCeilingToWhatItKeeps") : aGrownUpPoolStillAppliesTheLadderCeilingToWhatItKeeps()
    begin(policy, "openAndKidsOnlyAreUnchangedByTheGrownUpPolicy") : openAndKidsOnlyAreUnchangedByTheGrownUpPolicy()
    begin(policy, "aGrownUpPoolsCountsAddUpToWhatMatched") : aGrownUpPoolsCountsAddUpToWhatMatched()

    begin(own, "port: Kotlin whitespace is exactly Kotlin's") : portKotlinWhitespaceIsExactlyKotlins()
    begin(own, "port: blank and trim match Kotlin") : portKotlinBlankAndTrimMatchKotlin()
    begin(own, "port: a rating that is not text fails closed") : portTheSnapshotsRatingIsTextOrNothingAndAnythingElseFailsClosed()
    begin(own, "port: an unknown policy fails the evaluation") : portAnUnknownPolicyFailsTheEvaluationInsteadOfFallingThroughToALooserOne()
    begin(own, "port: the ceiling is checked before the policy") : portTheCeilingIsCheckedBeforeThePolicy()
    begin(own, "port: the filters apply after the hold and before the ceiling") : portTheFiltersApplyAfterTheHoldAndBeforeTheCeiling()
    begin(own, "port: duplicate IDs fail under every policy") : portDuplicateIdsStillFailUnderEveryPolicy()
    begin(own, "port: names are folded by ASCII only") : portAHoldedItemReadsTheSnapshotsFoldedNamesNotTheRawOnes()
    begin(own, "port: the rating facts are what the holds read") : portTheRatingFactsAreWhatTheHoldsRead()
    begin(own, "port: a megabyte of no-break spaces is still Kotlin-blank") : portAMegabyteOfNoBreakSpacesIsStillKotlinBlank()
    begin(own, "port: the cost does not grow with episodes times rating length") : portACostThatDoesNotGrowWithEpisodesTimesRatingLength()
    begin(own, "port: a failed evaluation is never a pool") : portAFailedEvaluationIsNeverAPoolAndAMistypedKidsPolicyIsOneOfThem()
    begin(own, "port: the grown-up gate reads junk as nothing to drop") : portTheGrownUpGateReadsJunkAsNothingToDrop()

    eqInt("the reference's lists were read: genres", RefKidGenres().count(), 8)
    eqInt("the reference's lists were read: studios", RefKidStudios().count(), 59)
    eqStr("the reference's kid hold version", RefKidVersion(), KidHoldVersionName())
    eqStr("the reference's grown-up hold version", RefGrownUpVersion(), GrownUpHoldVersionName())
    eqList("the reference's genres are the port's", KidHoldGenres(), RefKidGenres())
    eqList("the reference's studios are the port's", KidHoldStudios(), RefKidStudios())
    eqList("the reference's explicit tags are the port's", KidHoldExplicitTags(), RefExplicitTags())
    eqList("the reference's adult genres are the port's", KidHoldAdultGenres(), RefAdultGenres())
    eqList("the reference's explicit-tier tags are the port's", KidHoldExplicitTierTags(), RefExplicitTierTags())
    eqList("the reference's explicit-tier genres are the port's", KidHoldExplicitTierGenres(), RefExplicitTierGenres())
    eqList("the reference's gore tags are the port's", KidHoldGoreTags(), RefGoreTags())
    eqList("the reference's family veto tags are the port's", KidHoldFamilyVetoTags(), RefFamilyVetoTags())
    eqList("the reference's family veto genres are the port's", KidHoldFamilyVetoGenres(), RefFamilyVetoGenres())
    ' Every id of every entry, flattened in order, against the Kotlin list (not only the first entry).
    allIds = []
    for each entry in KidBumpListEntries()
        for each part in entry.ids
            allIds.push(part)
        end for
    end for
    eqList("the reference's bump list ids are the port's", allIds, RefBumpListIds())
    eqList("the reference's unrated spellings of the rating map are the port's", RatingMapUnrated(), RefRatingMapUnrated())
    eqList("the reference's ceiling choices are the port's", KidHoldCeilingChoices(), RefCeilingChoices())
    eqList("the reference's animated-family ratings are the port's", AnimatedFamilyRatings(), RefAnimatedFamilyRatings())
    eqList("the reference's unrated spellings are the port's", AnimatedFamilyUnratedSpellings(), RefAnimatedFamilyUnrated())
    eqStr("the reference's animation genre", AnimatedFamilyGenreAnimation(), RefAnimatedFamilyAnimation())
    eqStr("the reference's family genre", AnimatedFamilyGenreFamily(), RefAnimatedFamilyFamily())

    begin(vectors, "kid-hold-4.json") : kidHold4Vectors()
    begin(vectors5, "kid-hold-5.json") : kidHold5Vectors()
    begin(vectors6, "kid-hold-6.json to 15: ceilings") : ceilingVectors()
    begin(kid7, "aViolenceHeavyTagMovesAPgOrGpFilmToTeen") : aViolenceHeavyTagMovesAPgOrGpFilmToTeen()
    begin(kid7, "plainMurderAndKillerDoNotBump") : plainMurderAndKillerDoNotBump()
    begin(kid7, "theViolenceTagsNeverSendATitleToAdultOnTheirOwnButAnExplicitTagStillDoes") : theViolenceTagsNeverSendATitleToAdultOnTheirOwnButAnExplicitTagStillDoes()
    begin(kid7, "aSeriesTagMovesItsEpisodes") : aSeriesTagMovesItsEpisodes()
    begin(kid7, "aKidsTitleWithAFamilyVetoStaysKids") : aKidsTitleWithAFamilyVetoStaysKids()
    begin(kid7, "tvTokyoIsNotAKidStudioInAnySpelling") : tvTokyoIsNotAKidStudioInAnySpelling()
    begin(kid7, "aListedKidsSeriesIsFamily") : aListedKidsSeriesIsFamily()
    begin(kid7, "theListMatchesOnIdsNeverOnTheTitle") : theListMatchesOnIdsNeverOnTheTitle()
    begin(kid7, "theListCanNeverMoveATitleDown") : theListCanNeverMoveATitleDown()
    begin(kid7, "everyEntryHasAReasonAndIdsAndNoUnknownKeys") : everyEntryHasAReasonAndIdsAndNoUnknownKeys()
    begin(kid7, "theFirstEntryIsTheRenAndStimpyShow") : theFirstEntryIsTheRenAndStimpyShow()
    begin(kid7, "anUnknownSeriesOrAMovieIsNeverListed") : anUnknownSeriesOrAMovieIsNeverListed()
    begin(kid7, "horrorMovesAFamilyTitleToTeen") : horrorMovesAFamilyTitleToTeen()
    begin(kid7, "thrillerMysteryAndAPlainAdventureStayFamily") : thrillerMysteryAndAPlainAdventureStayFamily()
    begin(kid7, "horrorNeverLowersATitleOrPassesAnExplicitOne") : horrorNeverLowersATitleOrPassesAnExplicitOne()
    begin(kid7, "aKidsHorrorTitleStaysKidsAndABumpedHorrorOneIsTeen") : aKidsHorrorTitleStaysKidsAndABumpedHorrorOneIsTeen()
    begin(own, "port: the series provider ids are cleaned and never fail the series") : portTheSeriesProviderIdsAreCleanedAndNeverFailTheSeries()
    begin(own, "port: the bump list fails closed on what it cannot read") : portTheBumpListFailsClosedOnWhatItCannotRead()

    begin(ratingMapGroup, "tv14IsNeverReadAsACountryCode") : tv14IsNeverReadAsACountryCode()
    begin(ratingMapGroup, "aUsLadderNameMapsToItsRulesLadderRankExceptApproved") : aUsLadderNameMapsToItsRulesLadderRankExceptApproved()
    begin(approvedGroup, "approvedAndPassedFailAGAndAPg13CeilingOnACustomChannel") : approvedAndPassedFailAGAndAPg13CeilingOnACustomChannel()
    begin(approvedGroup, "withNoCeilingEverythingStillPasses") : withNoCeilingEverythingStillPasses()
    begin(approvedGroup, "theOpenReferenceIsUnchanged") : theOpenReferenceIsUnchanged()
    begin(own, "port: the rating map reads only text") : portTheRatingMapReadsOnlyText()
    begin(own, "port: Approved with a suffix is never a kid level") : portApprovedWithASuffixIsNeverAKidLevel()
    begin(own, "port: a very long rating is unknown and cheap") : portAVeryLongRatingIsUnknownAndCheap()
    begin(own, "port: an unknown or missing rating is adult") : portAnUnknownOrMissingRatingIsAdultWhateverElseTheTitleSays()
    begin(own, "port: the evaluator follows the tier limit of a young ceiling") : portTheEvaluatorFollowsTheTierLimitOfAYoungCeiling()
    begin(own, "port: the series rating alone decides under a ceiling") : portTheSeriesRatingAloneDecidesUnderACeiling()
    begin(own, "port: the evaluator drops explicit titles from grown-up") : portTheEvaluatorDropsExplicitFromGrownUp()
    begin(own, "port: the veto tags and genres send a title up") : portTheVetoTagsAndGenresSendATitleUpEvenWithKidsEvidence()
    begin(own, "port: Approved and the policy are fail closed") : portTheApprovedRuleAndThePolicyAreFailClosed()
    begin(own, "port: the rating facts carry the level") : portTheRatingFactsCarryTheLevel()

    for each group in [kid, grown, policy, animated, own, vectors, vectors5, vectors6, ratingMapGroup, approvedGroup, kid7]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
