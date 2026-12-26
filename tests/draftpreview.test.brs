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

    none = DraftPreviewOf(draftOf([{ kind: "genre", key: "No such genre", label: "No such genre" }]), snapshot, catalog, nowMs, -300, 650, target)
    check("a genre nothing has fits nothing", none.state = "nothingFits")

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
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
