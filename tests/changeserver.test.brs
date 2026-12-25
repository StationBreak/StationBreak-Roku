' Change server (#262), run: MainScene's onChangeServerRequested and onKeyEvent and SignInScene's changeServer and typedAddress, cut from the compiled scenes.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub showSignIn()
    m.changingServer = false
    m.log.push("showSignIn")
end sub

sub showLive()
    m.changingServer = false
    m.log.push("showLive")
end sub

sub showServer()
    m.log.push("showServer " + m.typed)
end sub

function JfAddressBaseUrl(address as string) as string
    return address
end function

sub main()
    m.total = 0
    m.failed = 0
    m.log = []
    stub = {
        log: m.log, callFunc: function(name as string) as boolean
            m.log.push(name)
            return true
        end function
    }
    m.signin = stub
    m.live = stub
    m.changingServer = false
    check("Back is left alone before Change server", not onKeyEvent("back", true) and m.log.count() = 0)
    onChangeServerRequested()
    check("the sign-in is shown, then its server screen asked for", m.log.join(",") = "showSignIn,changeServer" and m.changingServer)
    check("other keys are left alone", not onKeyEvent("down", true) and not onKeyEvent("back", false))
    m.log.clear()
    check("Back returns to the unreachable screen with its button focused", onKeyEvent("back", true) and m.log.join(",") = "cancelSignIn,showLive,focusUnreachable")
    check("and only once", not onKeyEvent("back", true))
    m.log.clear()
    m.session = { address: "http://192.0.2.1:8096" }
    changeServer()
    check("a stored http address is filled in without its scheme", m.log.peek() = "showServer 192.0.2.1:8096")
    m.session = { address: "https://example.invalid" }
    changeServer()
    check("an https one is kept", m.log.peek() = "showServer https://example.invalid")
    m.session = invalid
    changeServer()
    check("no session leaves the field empty", m.log.peek() = "showServer ")
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
