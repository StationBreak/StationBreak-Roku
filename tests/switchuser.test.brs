' Switch user from the Signed-in screen (#388), run: MainScene's showSignedIn, onSignedInExit and hidePicker, cut from the compiled scene.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' A stand-in node: callFunc records the call, and the picker's "hide" ends its asking, as LibraryPickerScene.hide does.
function node(log as object) as object
    return {
        log: log, visible: true, asking: true, route: { serverName: "Den" }, callFunc: function(name as string, arg = invalid as dynamic) as boolean
            m.log.push(name)
            if name = "hide"
                m.asking = false
                m.visible = false
            end if
            return true
        end function
    }
end function

sub main()
    m.total = 0
    m.failed = 0
    log = []
    m.picker = node(log)
    m.signedIn = node([])
    m.signin = node(log)

    showSignedIn()
    check("behind the Signed-in screen the pick is hidden and still asking", not m.picker.visible and m.picker.asking)
    onSignedInExit({ getData: function() as string
            return "switch"
        end function })
    check("Switch user ends the hidden pick, then signs in", not m.picker.asking and log.join(",") = "hide,switchUser")

    log.clear()
    hidePicker()
    check("a pick that is neither shown nor asking is left alone", log.count() = 0)

    ' The beacons over that: the pick's source leaves the set, so the next pick starts a pair of its own.
    step1 = DialogBeaconStep({}, "picker", true)
    step2 = DialogBeaconStep(step1.askers, "picker", false)
    check("ending the pick completes its pair", step2.signal = "complete")
    check("and the next pick initiates again", DialogBeaconStep(step2.askers, "picker", true).signal = "initiate")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
