' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless test of the channel builder's preview (#67): DraftPreview.bs over the synthetic library.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function draftOf(sources as object) as object
    return ChannelDraftWith(ChannelDraftNew(U64FromDecimal("7")), { name: "Mine", sources: sources })
end function

sub main()
    m.total = 0
    m.failed = 0
    snapshot = SyntheticSnapshotOf().value
    catalog = StarterCatalog().value
    nowMs = 1762578000000# + 80220000#
    target = { edit: false, previous: invalid, adult: false }
    drama = draftOf([{ kind: "genre", key: "Drama", label: "Drama" }])

    shown = DraftPreviewOf(drama, snapshot, catalog, nowMs, -300, 650, target)
    check("a genre with films is ready", shown.state = "ready")
    if shown.state = "ready"
        check("it counts the pool and its minutes", shown.count > 0 and shown.minutes >= shown.count)
        check("it lists what is next", shown.next.count() > 0 and shown.next.count() <= DraftPreviewNext())
        check("with titles", Len(shown.next[0].title) > 0)
        again = DraftPreviewOf(drama, snapshot, catalog, nowMs, -300, 650, target)
        check("the same draft previews the same", again.next[0].title = shown.next[0].title and again.count = shown.count)

        ' The lineup airs the same channel the same way.
        rules = DraftRulesFor(drama, -300, target, false)
        mine = LineupChannelNew({ id: "custom:1", numberOverride: 650, state: "on", source: LineupCustomNew(rules).value, onSinceMs: 0# }).value
        aired = LineupFromSnapshotCustom(mine, snapshot, snapshot.lookup("details"), catalog, {}, PoolIndexNew(snapshot))
        check("over the same pool as on air", aired <> invalid and aired.dayItems.count() = shown.count)
    end if

    ' A Tots channel names the picks it leaves out.
    picked = []
    for each id in snapshot.series
        picked.push({ kind: "show", key: id, label: id })
    end for
    tots = ChannelDraftWith(draftOf(picked), { tier: "tots" })
    held = DraftPreviewOf(tots, snapshot, catalog, nowMs, -300, ChannelTierNumbers("tots").first, target)
    check("a tots channel lists picks it leaves out", held.skipped <> invalid and held.skipped.count() > 0 and held.skipped.count() <= picked.count())
    ' Show A made a TV-Y kids show and Show B a TV-14 one: the first airs, the second is held back by its rating.
    kidded = SyntheticSnapshotOf().value
    ratings = { "20000000000000000000000000000001": "TV-Y", "20000000000000000000000000000002": "TV-14" }
    for each id in ratings
        marked = [kidded.series[id]]
        for each entry in kidded.items
            if entry.seriesId = id then marked.push(entry)
        end for
        for each o in marked
            o.foldedGenres = ["kids"]
            o.officialRating = ratings[id]
            o.ratingFacts = RatingFactsOf(ratings[id])
        end for
    end for
    mixed = DraftPreviewAnswer({ seq: 9, draft: tots, number: ChannelTierNumbers("tots").first, target: target, nowSeconds: 1762658220, utcOffsetMinutes: -300 }, kidded, catalog)
    byKey = {}
    for each pick in mixed.skipped
        byKey[pick.key] = pick
    end for
    check("the pick a tots channel airs is not listed", mixed.skipped.count() = picked.count() - 1 and byKey["20000000000000000000000000000001"] = invalid)
    second = byKey["20000000000000000000000000000002"]
    third = byKey["20000000000000000000000000000003"]
    check("a kids show is held back by its rating, under its name", second <> invalid and second.forKids and second.label = kidded.series["20000000000000000000000000000002"].name)
    check("another is not made for kids", third <> invalid and not third.forKids)
    check("no other channel does", DraftPreviewOf(draftOf(picked), snapshot, catalog, nowMs, -300, 650, target).skipped.count() = 0)
    none = DraftPreviewOf(draftOf([{ kind: "genre", key: "No such genre", label: "No such genre" }]), snapshot, catalog, nowMs, -300, 650, target)
    check("a genre nothing has fits nothing", none.state = "nothingFits")

    ' Extras are not previewed (ExtrasFilter.bs): a half-minute copy of every item changes nothing.
    padded = {}
    padded.append(snapshot)
    padded.items = []
    padded.items.append(snapshot.items)
    for each item in snapshot.items
        extra = {}
        extra.append(item)
        extra.id = "e" + Mid(item.id, 2)
        extra.runtimeMs = 30000#
        padded.items.push(extra)
    end for
    check("a clip under a minute is not counted", DraftPreviewOf(drama, padded, catalog, nowMs, -300, 650, target).count = shown.count)
    kept = ChannelDraftWith(drama, { kept: { sources: [] } })
    check("kept settings with no rules to read them from are unavailable", DraftPreviewOf(kept, snapshot, catalog, nowMs, -300, 650, target).state = "unavailable")
    request = { seq: 4, draft: drama, number: 650, target: target, nowSeconds: 1762658220, utcOffsetMinutes: -300 }
    answer = DraftPreviewAnswer(request, snapshot, catalog)
    check("the answer carries its number and three titles", answer.seq = 4 and answer.state = "ready" and answer.next.count() > 0 and answer.next.count() <= 3 and Len(answer.next[0]) > 0)
    ' The gate: a rebuild asked for during a preview run is made once the task is free, before the next preview.
    sent = PreviewGateStep(false, false, false, true)
    check("a free task takes the preview", sent.action = "send" and sent.running and sent.again)
    held = PreviewGateStep(true, true, true, true)
    check("a busy task is left alone", held.action = "" and held.running and held.rebuild and held.again)
    owed = PreviewGateStep(false, held.running, held.rebuild, true)
    check("the owed rebuild comes first", owed.action = "rebuild" and not owed.running and not owed.rebuild and owed.again)
    done = PreviewGateStep(false, true, false, false)
    check("then nothing is owed", done.action = "" and not done.running and not done.again)
    searched = DraftPreviewAnswer({ seq: 5, search: "ab", draft: ChannelDraftNew(1#), number: 650, target: target, nowSeconds: 1762658220, utcOffsetMinutes: -300 }, snapshot, catalog)
    check("a search is answered with nothing picked", searched.seq = 5 and searched.state = "" and searched.search = "ab" and searched.hits <> invalid)
    ' The library's names for picked titles, and what a search of one of them finds.
    showId = ""
    for each id in snapshot.series
        if showId = "" then showId = id
    end for
    film = invalid
    for each item in snapshot.items
        if film = invalid and not item.isEpisode and item.deletedAtMs = invalid and item.name <> invalid then film = item
    end for
    picks = { sources: [{ kind: "show", key: showId }, { kind: "pick", key: film.id }, { kind: "genre", key: "Drama" }] }
    names = DraftPreviewNames(picks, snapshot)
    check("picked titles take the library's names", names.count() = 2 and names[showId] = snapshot.series[showId].name and names[film.id] = film.name)
    named = DraftPreviewAnswer({ seq: 6, search: film.name, draft: ChannelDraftNew(1#), number: 650, target: target, nowSeconds: 1762658220, utcOffsetMinutes: -300 }, snapshot, catalog)
    found = false
    for each hit in named.hits
        if hit.key = film.id and hit.kind = "pick" then found = true
    end for
    check("a search by a film's name finds it", found)
    ' What is left out wins over what is picked, and its title is named.
    without = ChannelDraftWith(drama, { leaveOut: [{ kind: "genre", key: "Drama", label: "Drama" }] })
    emptied = DraftPreviewAnswer({ seq: 7, draft: without, number: 650, target: target, nowSeconds: 1762658220, utcOffsetMinutes: -300 }, snapshot, catalog)
    check("leaving the picked genre out leaves nothing", emptied.state = "nothingFits")
    check("a left-out film is named", DraftPreviewNames({ sources: [], leaveOut: [{ kind: "pick", key: film.id }] }, snapshot)[film.id] = film.name)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
