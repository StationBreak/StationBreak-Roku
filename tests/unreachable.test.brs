' Fire's "Can't connect to your server" screen (#262), run: showUnreachable and hideSyncScreen cut from the compiled LiveScene, with the nodes stood in for.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub showRestCard(title as string, line as string)
    hideSyncScreen()
    m.title = title
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.syncStan = { cue: "firstSyncFailed" }
    m.syncRetry = { visible: false, text: "", translation: [0, 0], focused: false, setFocus: sub(on)
            m.focused = on
        end sub, hasFocus: function()
            return m.focused
        end function }
    m.changeServer = { visible: false, text: "", focused: false, setFocus: sub(on)
            m.focused = on
        end sub, hasFocus: function()
            return m.focused
        end function }
    m.top = { setFocus: sub(on)
        end sub }
    for each name in ["syncTrack", "syncFill", "syncCount", "unreachableMessage", "unreachableDetails"]
        m[name] = { visible: false }
    end for
    m.syncRetry.translation = [800, 580]
    showFailReason(ServerFailure("ServerError"))
    check("the failed library screen says why, Retry below it", m.unreachableMessage.visible and m.unreachableDetails.text = "Server error" and m.syncRetry.translation[0] = 800 and m.syncRetry.translation[1] = 670)
    showUnreachable("Timeout")
    check("Fire's title", m.title = "Can" + chr(8217) + "t connect to your server")
    check("the reason in Fire's words", m.unreachableMessage.visible and m.unreachableMessage.text = ServerFailure("Timeout").message and m.unreachableDetails.visible and m.unreachableDetails.text = "Timed out")
    check("Retry has the focus", m.syncRetry.visible and m.syncRetry.text = "Retry" and m.syncRetry.focused)
    check("Change server is beside it", m.changeServer.visible and m.changeServer.text = "Change server")
    check("Stan's line", StanHostModel(m.syncStan.cue, 12).line = "CAN'T FIND THE STATION" and StanHostModel(m.syncStan.cue, 12).mood = "lost")
    showUnreachable("NoSuchReason")
    check("an unknown reason still says something", m.unreachableMessage.text = ServerFailure("NoSuchReason").message and m.unreachableDetails.text = "Unknown error")
    check("right moves to Change server, left back", unreachableArrow("right") and m.changeServer.focused and unreachableArrow("left") and m.syncRetry.focused)
    check("other keys are not taken", not unreachableArrow("OK"))
    m.syncRetry.focused = false
    m.changeServer.focused = true
    m.sceneFocused = false
    m.top = { owner: m, setFocus: sub(on)
            m.owner.sceneFocused = on
        end sub }
    hideSyncScreen()
    check("the scene takes the focus back from Change server", m.sceneFocused)
    check("no arrows once hidden", not unreachableArrow("right"))
    check("any other card takes it all away", not m.unreachableMessage.visible and not m.unreachableDetails.visible and not m.syncRetry.visible and not m.changeServer.visible and m.syncStan.cue = "")
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
