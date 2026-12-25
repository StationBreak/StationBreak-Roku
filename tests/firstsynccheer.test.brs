' The first sync's cheer (#262), run: showCheer, endCheer and cheerKey cut from the compiled LiveScene, with the nodes stood in for.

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
    m.firstSync = true
    m.cheer = { visible: false }
    m.cheerStan = { cue: "" }
    m.cheerTimer = { control: "" }
    m.labels = { cheerTitle: {}, cheerLine: {} }
    m.top = { labels: m.labels, findNode: function(id as string) as object
            return m.labels[id]
        end function }
    check("no cheer, no key taken", not cheerKey(true))
    showCheer()
    check("Fire's words", m.labels.cheerTitle.text = "Your library is ready" and m.labels.cheerLine.text = "Tuning in" + chr(8230))
    check("shown, timed, once", m.cheer.visible and m.cheerTimer.control = "start" and not m.firstSync)
    check("Stan's line and pose", StanHostModel(m.cheerStan.cue, 12).line = "WE'RE ON THE AIR!" and StanHostModel(m.cheerStan.cue, 12).mood = "content")
    check("a release is taken and leaves it up", cheerKey(false) and m.cheer.visible)
    check("a press is taken and ends it", cheerKey(true) and not m.cheer.visible and m.cheerStan.cue = "" and m.cheerTimer.control = "stop")
    check("the next key is the app's", not cheerKey(true))
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
