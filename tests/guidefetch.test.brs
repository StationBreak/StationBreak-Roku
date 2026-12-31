' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' The guide panel's fetch for the rested programme, run: askAboutRested from the compiled GuideOverlay and onGuideRested, stopGuideDetails and onGuideDetails from the compiled LiveScene (cut by test-runner.js), with the
' task and event stood in for. Only synthetic ids.

sub check(name as string, ok as boolean)
    m.ran = m.ran + 1
    if ok
        print "PASS " + name
    else
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function GuideIsOnChannel(state as object) as boolean
    return state.onChannel
end function

function activeSession() as dynamic
    if m.signedIn then return { baseUrl: "http://h" }
    return invalid
end function

function fakeTask() as object
    m.made = m.made + 1
    return {
        id: m.made,
        control: "",
        cancel: false,
        observeField: sub(field, handler)
        end sub,
        unobserveField: sub(field)
        end sub,
        isSameNode: function(other) as boolean
            return other.id = m.id
        end function
    }
end function

function answer(node as object, itemId as string) as object
    return {
        node: node,
        data: { itemId: itemId, kind: "details", details: { hasSubtitles: true } },
        getRoSGNode: function() as object
            return m.node
        end function,
        getData: function() as object
            return m.data
        end function
    }
end function

sub scene()
    m.guide = { restedItem: "", panelMore: invalid }
    m.guideOpen = true
    m.mode = "session"
    m.signedIn = true
    m.detailsCache = {}
    m.guideDetailsTask = invalid
    m.guideItemId = ""
    m.made = 0
end sub

sub main()
    m.ran = 0
    m.failed = 0

    ' The guide asks once for the programme the focus rests on, never for the channel box, the first visit's note or a slate.
    m.top = { restedItem: "" }
    m.askedItem = ""
    m.firstVisitNote = false
    m.state = { onChannel: true }
    m.panelDetails = { itemId: "a" }
    askAboutRested()
    check("ask: not for the channel box", m.top.restedItem = "")
    m.state = { onChannel: false }
    m.panelDetails = { itemId: "" }
    askAboutRested()
    check("ask: not for a slate", m.top.restedItem = "")
    m.panelDetails = { itemId: "a" }
    askAboutRested()
    check("ask: the rested programme", m.top.restedItem = "a")
    m.top.restedItem = ""
    askAboutRested()
    check("ask: once", m.top.restedItem = "")

    scene()
    m.guide.restedItem = "a"
    onGuideRested()
    first = m.guideDetailsTask
    check("fetch: one task, run for the item", m.made = 1 and first.itemId = "a" and first.control = "RUN")
    m.guide.restedItem = "b"
    onGuideRested()
    check("fetch: a move on stops the old task", first.cancel and first.control = "STOP" and m.guideDetailsTask.itemId = "b")
    onGuideDetails(answer(first, "a"))
    check("fetch: the old task's answer is not read", m.guide.panelMore = invalid and m.detailsCache.count() = 0)
    onGuideDetails(answer(m.guideDetailsTask, "b"))
    check("fetch: the answer goes to the panel and the cache", m.guide.panelMore.itemId = "b" and m.guide.panelMore.more.hasSubtitles and m.detailsCache.count() = 1 and m.guideDetailsTask = invalid)
    m.guide.panelMore = invalid
    onGuideRested()
    check("fetch: a cached item asks nothing", m.made = 2 and m.guide.panelMore.itemId = "b")

    scene()
    m.guide.restedItem = "c"
    onGuideRested()
    m.guideOpen = false
    onGuideDetails(answer(m.guideDetailsTask, "c"))
    check("fetch: a closed guide draws and caches nothing", m.guide.panelMore = invalid and m.detailsCache.count() = 0)
    scene()
    m.signedIn = false
    m.guide.restedItem = "d"
    onGuideRested()
    check("fetch: nothing is asked with no session", m.made = 0)


    ' The logo (PanelLogo): the text title stays until the picture is on screen, and whenever there is none.
    m.top = { source: "http://h/a", ready: false, visible: false, plated: false }
    m.image = { uri: "", loadStatus: "loading", bitmapWidth: 100, bitmapHeight: 30 }
    m.plate = {}
    m.titleLogo = m.top
    m.detailTitle = {}
    onSource()
    onLoadStatus()
    onLogoReady()
    check("logo: the title stays while it loads", not m.top.visible and m.detailTitle.visible and m.image.uri = "http://h/a")
    m.image.loadStatus = "failed"
    onLoadStatus()
    onLogoReady()
    check("logo: the title stays when it fails", not m.top.ready and m.detailTitle.visible)
    m.image.loadStatus = "ready"
    onLoadStatus()
    onLogoReady()
    check("logo: a loaded one replaces the title", m.top.ready and m.top.visible and not m.detailTitle.visible and m.image.width = 100)
    m.top.source = ""
    onSource()
    onLoadStatus()
    onLogoReady()
    check("logo: none brings the title back, whatever still loads", not m.top.ready and not m.top.visible and m.detailTitle.visible)

    print "DONE " + m.ran.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
