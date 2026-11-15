' Headless test for src/source/playback/ReportVisit.bs: what the live scene sends the reporting task for a block. All ids are made up.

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
    item = "aaaaaaaabbbbbbbbccccccccdddddddd"
    visit = ReportVisitNew("synthetic-channel-3", 1000000#, item, 120000#, 5000000#, 2700000#)
    check("a visit for a real id", visit <> invalid)
    check("its key", visit.key.channelId = "synthetic-channel-3" and visit.key.blockStartMs = 1000000# and visit.key.itemId = item)
    check("its target: the item's own source, no play session, transcode, the runtime", visit.target.sourceId = item and visit.target.playSessionId = invalid and visit.target.playMethod = "Transcode" and visit.target.runtime = 2700000#)
    check("not open and not stalled yet", not visit.open and not visit.stalled)
    event = ReportVisitEvent(visit, 1, 5004000#)
    check("the Visit event goes on from the offset plus the time since the tune", event.type = "Visit" and event.sittingId = 1 and event.fromMs = 124000#)
    check("a clock behind the tune adds nothing", ReportVisitEvent(visit, 1, 4000000#).fromMs = 120000#)
    check("an unknown runtime is invalid (never marked played)", ReportVisitNew("c", 0#, item, 0#, 0#, 0#).target.runtime = invalid and ReportVisitNew("c", 0#, item, 0#, 0#, invalid).target.runtime = invalid)
    check("a negative offset starts at 0", ReportVisitNew("c", 0#, item, -5#, 0#, invalid).offsetMs = 0#)
    check("an id that is not one gives no visit", ReportVisitNew("c", 0#, "../x", 0#, 0#, invalid) = invalid and ReportVisitNew("c", 0#, "", 0#, 0#, invalid) = invalid)
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
