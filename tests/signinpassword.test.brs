' Headless tests of SignInScene's password gate: where the transport would refuse a password, no user name or password field is shown.
' The runner compiles the scene's own script without startTask, askText, choose, appIdentity and JfBuildTransportProfile; they are
' stood in for here. All names and addresses are made up.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' ------------------------------------------------------------------------------------------------ stand-ins

function JfBuildTransportProfile() as object
    return m.profile
end function

function appIdentity() as object
    return { clientName: "c", deviceName: "d", appVersion: "1" }
end function

function startTask(request as object, parser as string, args as object, session as object) as object
    m.calls.push(parser)
    return { parser: parser, unobserveField: sub(field)
        end sub }
end function

' A button that remembers the focus; `focused` of one is cleared by the test where it matters.
function fakeButton() as object
    return { text: "", focused: false, visible: false, setFocus: sub(on)
            m.focused = on
        end sub, hasFocus: function()
            return m.focused
        end function }
end function

' Keeps what is observed, so that pressBack only reaches a handler the scene wired.
function fakeDialog() as object
    return { observed: {}, observeFieldScoped: sub(field, handler)
            m.observed[field] = handler
        end sub, unobserveFieldScoped: sub(field)
        end sub }
end function

sub askText(title as string, message as string, secure as boolean, initial as string, hint = "" as string, details = "" as string)
    m.fields.push(title)
    m.asked = { title: title, message: message, hint: hint, details: details }
    m.dialog = fakeDialog()
end sub

sub choose(title as string, message as string, buttons as object, details = "" as string)
    m.shown = { title: title, message: message, buttons: buttons, details: details }
    m.dialog = fakeDialog()
end sub

' ------------------------------------------------------------------------------------------------ driving the scene

sub reset(profile as object, scheme as string, host as string)
    m.profile = profile
    m.address = JfServerAddress(scheme, host, 8096, "", false).value
    m.acknowledgement = m.address
    m.info = { name: "Synthetic" }
    m.preset = invalid
    m.username = ""
    m.deviceId = "device"
    m.dialog = invalid
    m.task = invalid
    m.qc = invalid
    m.status = { text: "" }
    m.stan = { cue: "" }
    m.title = { visible: true }
    m.server = { visible: false }
    m.serverAddress = fakeButton()
    m.serverTest = fakeButton()
    m.serverError = { visible: false }
    m.serverErrorButtons = [fakeButton(), fakeButton()]
    m.errorActions = []
    m.tried = ""
    m.clearPending = false
    m.qcScreen = { visible: false }
    m.qcCode = { text: "" }
    m.qcWaiting = { text: "" }
    m.qcCancel = fakeButton()
    m.foundContinue = fakeButton()
    m.foundEdit = fakeButton()
    m.welcome = { visible: false }
    m.welcomeButton = fakeButton()
    m.found = { visible: false }
    m.typed = ""
    m.switching = invalid
    m.ended = false
    m.session = invalid
    m.logoutTask = invalid
    m.pending = []
    m.global = {}
    m.store = { Delete: function(key)
            return true
        end function, Flush: function()
            return true
        end function }
    m.qcTimer = { control: "" }
    m.qcClock = { totalMilliseconds: function()
            return 0
        end function }
    m.nodes = { qcCleartext: { text: "" }, qcInstructions: { text: "" }, qcEnded: { text: "" }, title: { visible: true }, serverErrorMessage: {}, serverSpinner: {}, serverErrorDetails: {}, welcomeTitle: {}, welcomeTagline: {}, welcomeBody: {}, foundTitle: {}, foundVersion: {}, foundCleartext: {} }
    m.top = { asking: false, signedIn: false, nodes: m.nodes, setFocus: sub(on)
        end sub, findNode: function(id)
            return m.nodes[id]
        end function }
    m.calls = []
    m.fields = []
    m.shown = invalid
end sub

sub answer(value as dynamic)
    runQuickConnect(JfQcOnAnswer(m.qc, JfOk(value), 0))
end sub

sub press(index as integer)
    onDialogButton({ index: index, getData: function()
            return m.index
        end function })
end sub

' Back closes a dialog without a button: all the scene hears is wasClosed, and only if it asked to.
sub pressBack()
    ' Some tests put their own dialog in m.dialog, with no record of what is observed.
    if m.dialog = invalid
        return
    end if
    if not m.dialog.doesExist("observed")
        return
    end if
    if m.dialog.observed.doesExist("wasClosed")
        if m.dialog.observed["wasClosed"] = "onChoiceDialogClosed"
            onChoiceDialogClosed()
        end if
    end if
end sub

function blocked() as boolean
    if m.fields.count() <> 0 or m.step <> "quickConnectNeeded" or m.shown = invalid
        return false
    end if
    return instr(1, m.shown.message, "Turn on Quick Connect") > 0 and m.shown.buttons.count() = 2 and m.shown.buttons[0] = "Try again" and m.shown.buttons[1] = "Edit address"
end function

function lastCall() as string
    if m.calls.count() = 0
        return ""
    end if
    return m.calls[m.calls.count() - 1]
end function

sub main()
    m.total = 0
    m.failed = 0
    release = JfTransportProfile()
    debug = JfDebugSignInProfile()

    for each server in [["https", "media.example.com"], ["http", "192.168.1.10"]]
        where = "release " + server[0] + ": "
        reset(release, server[0], server[1])
        startQuickConnect()
        answer(false)
        check(where + "Quick Connect off shows the message and no form", blocked())
        check(where + "with Fire's details line", m.shown.details = "Quick Connect disabled")
        press(0)
        check(where + "Try again asks the server again", lastCall() = "quickConnectEnabled")
        answer(true)
        check(where + "with Quick Connect now on it continues", lastCall() = "quickConnectInitiate" and m.fields.count() = 0)
    end for

    ' What Stan does at each step (#261).
    reset(release, "https", "media.example.com")
    startQuickConnect()
    check("Stan waits through Quick Connect", m.stan.cue = "quickConnect")
    answer(false)
    check("Stan shrugs when Quick Connect is off", m.stan.cue = "shrug")
    reset(debug, "https", "192.168.1.10")
    askUsername()
    check("Stan idles at the user name", m.stan.cue = "signInIdle")
    askPassword()
    check("Stan idles at the password", m.stan.cue = "signInIdle")
    onCredentials("p")
    check("Stan is busy while signing in", m.stan.cue = "signInBusy")
    onAuthenticated(JfFail("HttpUnauthorized"), { address: m.address, acknowledgement: m.acknowledgement })
    check("a refused password is a failed sign-in", m.stan.cue = "signInFailed")
    m.step = "password"
    check("over https the password dialog has the step and no notice", instr(1, dialogLines("Sign in to Synthetic").join("|"), "Step 2 of 3|Sign in to Synthetic") = 1 and instr(1, dialogLines("Sign in to Synthetic").join("|"), "Not encrypted") = 0)
    m.step = "address"
    check("the address dialog has neither", instr(1, dialogLines("For example").join("|"), "Step") = 0)
    kept = m.address
    m.address = JfAddressAttempts(JfParseAddress("http://192.168.1.10").value)[0]
    m.step = "username"
    check("over http the username dialog says it is not encrypted, under the headline", instr(1, dialogLines("Sign in to Synthetic", "help").join("|"), "Step 2 of 3|Sign in to Synthetic|Not encrypted (http)|help") = 1)
    check("and ends with Fire's phone tip", dialogLines("Sign in to Synthetic", "help").peek() = ServerPhoneTip())
    m.step = "password"
    check("which the password dialog does not repeat", instr(1, dialogLines("Sign in to Synthetic").join("|"), ServerPhoneTip()) = 0)
    m.address = kept
    check("and reads Fire's words", m.shown.message = "Wrong username or password. Check both, then sign in." and m.shown.buttons.join(",") = "OK")
    check("with Fire's details line under it", m.shown.details = "Unauthorized")
    showFailure({ reason: "HttpForbidden" }, "address", "signInFailed")
    check("a failure that goes back to the address offers Edit address", m.shown.buttons.join(",") = "Edit address")
    showMessage("This device could not keep the sign-in.", "address")
    check("this device's own trouble keeps OK", m.shown.buttons.join(",") = "OK")
    check("the details line is a second block of the dialog", withNotice("a", "b").join("|") = "a|b" and withNotice("a").join("|") = "a")
    onAuthenticated(JfFail("TransportUnsafe"), { address: m.address, acknowledgement: m.acknowledgement })
    check("a password this device cannot send keeps this channel's words", m.shown.message = JfSignInMessage(JfFail("TransportUnsafe")) and m.shown.details = "")
    showMessage("x", "address")
    check("this device's own trouble has no shrug", m.stan.cue = "standingBy")

    reset(release, "https", "media.example.com")
    startQuickConnect()
    answer(true)
    check("Quick Connect on asks for a code", lastCall() = "quickConnectInitiate" and m.fields.count() = 0)

    reset(release, "https", "media.example.com")
    startQuickConnect()
    answer(true)
    runQuickConnect(JfQcOnAnswer(m.qc, JfFail("HttpUnauthorized"), 0))
    check("a refused code request is Quick Connect off too", blocked())

    reset(debug, "http", "192.168.1.10")
    startQuickConnect()
    answer(false)
    check("the password fallback over http has the details line too", m.shown.title = "Quick Connect is off" and m.shown.details = "Quick Connect disabled")

    reset(release, "https", "media.example.com")
    showQuickConnectNeeded()
    check("with no word that Quick Connect is off, no details line says it", m.shown.details = "")
    press(1)
    check("Edit address shows the server screen", m.step = "server" and m.server.visible and m.fields.count() = 0)
    onServerTest()
    check("Test with no address says so on the screen and asks nothing of a server", m.step = "server" and m.serverError.visible and m.nodes.serverErrorMessage.text = ServerBlankMessage() and m.errorActions.count() = 0 and m.serverAddress.focused and m.calls.count() = 0)
    askAddress()
    onServerAddress()
    check("a press on the address opens the keyboard", m.step = "address" and m.fields.count() = 1 and m.fields[0] = "Server address")
    m.dialog = { text: "media.example.com", observeFieldScoped: sub(field, handler)
        end sub, unobserveFieldScoped: sub(field)
        end sub }
    press(0)
    check("OK keeps the address and returns to the screen", m.step = "server" and m.typed = "media.example.com" and m.serverAddress.text = "media.example.com")

    reset(release, "https", "media.example.com")
    askAddress()
    check("the address has the focus first", m.serverAddress.focused)
    check("down goes to Test", onKeyEvent("down", true) and m.serverTest.focused)
    m.serverAddress.focused = false
    check("up goes back to the address", onKeyEvent("up", true) and m.serverAddress.focused)
    m.serverAddress.focused = false
    m.serverTest.focused = true
    onServerTest()
    onMessageClosed()
    check("Back on a message returns to a live server screen", m.step = "server")
    onServerAddress()
    onKeyboardClosed()
    check("Back on the address keyboard returns to the server screen", m.step = "server")
    m.step = "username"
    onKeyboardClosed()
    check("Back on the user name keyboard returns to the server screen", m.step = "server")
    m.step = "found"
    m.foundContinue.focused = true
    check("right goes to Edit address", onKeyEvent("right", true) and m.foundEdit.focused)
    m.foundContinue.focused = false
    check("left goes back to Continue", onKeyEvent("left", true) and m.foundContinue.focused)

    reset(release, "https", "media.example.com")
    startQuickConnect()
    answer(false)
    pressBack()
    check("Back on the question goes to the server screen", m.step = "server" and m.server.visible)

    reset(release, "https", "media.example.com")
    startQuickConnect()
    check("Quick Connect is a screen with Cancel focused", m.qcScreen.visible and m.qcCancel.focused and not m.title.visible and m.qcWaiting.text = QuickConnectGettingCode())
    check("Quick Connect words", QuickConnectHeadline() = "Sign in with Quick Connect" and QuickConnectCancel() = "Cancel" and QuickConnectWaiting() = "Waiting for approval" + chr(8230))
    check("Quick Connect instructions", QuickConnectInstructions() = "On another device signed in to this server, open Quick Connect in its settings and enter this code.")
    onKeyEvent("back", true)
    check("Back cancels Quick Connect to the server screen", m.step = "server" and m.server.visible and not m.qcScreen.visible)
    startQuickConnect()
    onQcCancel()
    check("Cancel cancels Quick Connect", m.step = "server" and m.server.visible and not m.qcScreen.visible)
    reset(release, "http", "192.168.1.10")
    m.typed = "192.168.1.10"
    m.step = "confirm"
    m.dialog = fakeDialog()
    press(0)
    check("Cancel on the cleartext question keeps the address and focuses Test", m.step = "server" and m.serverAddress.text = "192.168.1.10" and m.serverTest.focused)
    reset(debug, "https", "192.168.1.10")
    askPassword()
    m.dialog.text = "x"
    press(2)
    check("Cancel on the password keyboard goes to the server screen", m.step = "server")
    startQuickConnect()
    answer(true)
    answer({ code: "123456", secret: "synthetic" })
    check("the issued code shows with the waiting line", m.qcCode.text = "123456" and m.qcWaiting.text = QuickConnectWaiting())
    check("the screen says how to approve it", instr(1, m.nodes.qcInstructions.text, QuickConnectInstructions()) > 0 and m.nodes.qcCleartext.text = "")
    onQcCancel()
    reset(release, "http", "192.168.1.10")
    startQuickConnect()
    check("an http address says so on the Quick Connect screen", m.nodes.qcCleartext.text = ServerFoundCleartext())

    reset(debug, "http", "192.168.1.10")
    startQuickConnect()
    answer(false)
    check("debug, allowed address: the password is still offered", m.step = "passwordFallback")
    press(0)
    check("debug, allowed address: the form shows", m.step = "username" and m.fields.count() = 1 and m.fields[0] = "Username")

    reset(debug, "https", "192.168.1.10")
    startQuickConnect()
    answer(false)
    check("Quick Connect off reads Fire's words", m.shown.message = ServerFailure("QuickConnectDisabled").message)
    press(0)
    check("debug, allowed https address: the message leads to the form", m.fields.count() = 1 and m.fields[0] = "Username")

    reset(debug, "https", "media.example.com")
    startQuickConnect()
    answer(false)
    check("debug, public host: the message and no form", blocked())

    reset(debug, "https", "media.example.com")
    askUsername()
    check("debug, Password chosen for a public host: no form", blocked())

    ' Fire's Switch user: signed out, then the sign-in for the same server, with no address typed and no found-server screen.
    for each server in [["https", "media.example.com"], ["http", "192.168.1.10"]]
        where = "switch user " + server[0] + ": "
        reset(release, server[0], server[1])
        m.session = { address: m.address, acknowledgement: m.address, token: "synthetic", deviceId: "device" }
        kept = JfAddressBaseUrl(m.address)
        switchUser()
        check(where + "forgets the session", m.session = invalid and m.global.session.count() = 0 and m.top.signedIn = false)
        check(where + "says it is signing out, not testing", m.nodes.serverErrorMessage.text = SignedInSwitching() and m.stan.cue = "signedIn")
        check(where + "asks the same address again, only", lastCall() = "publicInfo" and m.attempts.count() = 1 and JfAddressBaseUrl(m.address) = kept)
        onProbed(JfOk({ name: "Synthetic" }))
        check(where + "goes to the sign-in with no found screen and no cleartext question", m.step = "qc" and m.qcScreen.visible and not m.found.visible and m.shown = invalid)
        check(where + "keeps the cleartext yes", JfAddressBaseUrl(m.acknowledgement) = kept)
    end for

    reset(release, "https", "media.example.com")
    m.session = { address: m.address, acknowledgement: m.address, token: "synthetic", deviceId: "device" }
    switchUser()
    onProbed(JfFail("Timeout"))
    check("switch user with the server away: the server screen with the address filled in", m.step = "server" and m.serverError.visible and m.serverAddress.text = "https://media.example.com:8096")
    onServerTest()
    onProbed(JfOk({ name: "Synthetic", version: "1" }))
    check("and a Test after that shows the found server as usual", m.step = "found" and m.found.visible)

    reset(release, "https", "media.example.com")
    m.session = { address: m.address, acknowledgement: m.address, token: "synthetic", deviceId: "device" }
    sessionExpired()
    check("an expired sign-in asks the server without saying it is signing out", m.nodes.serverErrorMessage.text = ServerTesting() and m.stan.cue = "serverTesting")

    reset(release, "https", "media.example.com")
    askAddress()
    m.typed = "media.example.com"
    onServerTest()
    m.attemptIndex = m.attempts.count() - 1
    old = JfFail("UnsupportedVersion")
    old.found = { major: 10, minor: 9, patch: 0 }
    onProbed(old)
    check("a Test of an old server names its version", instr(1, m.nodes.serverErrorMessage.text, "is version 10.9.0.") > 0)

    ' Fire's sign-out goes to the server screen with the address still there.
    reset(release, "https", "media.example.com")
    m.session = { address: m.address, acknowledgement: m.address, token: "synthetic", deviceId: "device" }
    signOut()
    check("sign out keeps the address on the server screen, with Test focused", m.step = "server" and m.session = invalid and m.serverAddress.text = "https://media.example.com:8096" and m.serverTest.focused)

    ' Back closes a dialog with no button, so every step that opens one has to listen for it.
    reset(release, "https", "media.example.com")
    showMessage("x", "address")
    check("a message listens for Back", m.dialog.observed["wasClosed"] = "onMessageClosed")
    askAddress()
    onServerAddress()
    check("the address keyboard listens for Back", m.dialog.observed["wasClosed"] = "onKeyboardClosed")
    reset(debug, "https", "192.168.1.10")
    askUsername()
    check("the user name keyboard listens for Back", m.dialog.observed["wasClosed"] = "onKeyboardClosed")
    askPassword()
    check("the password keyboard listens for Back", m.dialog.observed["wasClosed"] = "onKeyboardClosed")

    ' The dialogs' words (Fire's signin_*), and a username the check refuses.
    reset(debug, "https", "192.168.1.10")
    askUsername()
    check("the username dialog reads as Fire's", m.asked.title = "Username" and m.asked.message = "Sign in to Synthetic" and m.asked.details = SignInHelp() and m.asked.hint = "Your username")
    askPassword()
    check("the password dialog reads as Fire's", m.asked.title = "Password" and m.asked.message = "Sign in to Synthetic" and m.asked.hint = "Your password")
    ' The password keyboard's middle button shows and hides what was typed without leaving the keyboard.
    askPassword()
    m.dialog.textEditBox = { secureMode: true }
    m.dialog.text = "synthetic"
    press(1)
    check("Show password unmasks and keeps the keyboard", m.dialog <> invalid and m.step = "password" and not m.dialog.textEditBox.secureMode and m.dialog.text = "synthetic")
    press(1)
    check("pressing it again masks", m.dialog.textEditBox.secureMode)
    reset(debug, "https", "192.168.1.10")
    askUsername()
    m.dialog.text = "  "
    press(0)
    check("a blank username reads as Fire's, with its details line", m.shown.message = SignInBlankUsername().message and m.shown.details = "Username is empty")
    reset(debug, "https", "192.168.1.10")
    askUsername()
    m.dialog.text = String(JfMaxCredentialChars() + 1, "a")
    press(0)
    check("an over-long username says so", m.shown.message = SignInLongUsername() and m.shown.details = "")

    ' The Quick Connect screen also goes when the flow ends by itself.
    for each ending in ["Expired", "Denied"]
        reset(release, "https", "media.example.com")
        startQuickConnect()
        finishQuickConnect({ state: ending })
        check(ending + " hides the Quick Connect screen", not m.qcScreen.visible and m.title.visible and m.step = "message")
        check(ending + " reads Fire's words, with the button they name", m.shown.message = ServerFailure("QuickConnect" + ending).message and m.shown.buttons.join(",") = "Quick Connect")
        check(ending + " has its details line", m.shown.details = ServerFailure("QuickConnect" + ending).details and m.shown.details <> "")
        press(0)
        check(ending + ": that button starts Quick Connect again", m.step = "qc" and m.qcScreen.visible)
    end for

    reset(release, "https", "media.example.com")
    startQuickConnect()
    finishQuickConnect({ state: "SignedIn", auth: {} })
    check("SignedIn hides the Quick Connect screen", not m.qcScreen.visible and m.title.visible)

    reset(release, "https", "media.example.com")
    m.info = { name: "Synthetic", version: invalid }
    showWelcome()
    check("Stan greets on the welcome screen", m.stan.cue = "welcome")
    askAddress()
    check("Stan asks on the server screen", m.stan.cue = "serverIdle")
    showFound()
    check("Stan cheers a found server", m.stan.cue = "serverFound")

    reset(release, "https", "media.example.com")
    askAddress()
    m.typed = "media.example.com"
    onServerTest()
    check("Testing spins beside its words", m.nodes.serverSpinner.visible and m.nodes.serverSpinner.control = "start" and m.nodes.serverErrorMessage.translation[0] = 156)
    cancelTest()
    check("a cancelled Test stops the spinner", not m.nodes.serverSpinner.visible and m.nodes.serverSpinner.control = "stop" and m.nodes.serverErrorMessage.translation[0] = 96)

    ' A failed Test stays on the server screen (Fire's ErrorPanel): why, and its buttons.
    reset(release, "https", "media.example.com")
    askAddress()
    m.typed = "media.example.com:8096"
    m.preset = { address: "media.example.com", username: "u", password: "p" }
    onServerTest()
    calls = m.calls.count()
    m.attemptIndex = m.attempts.count() - 1
    onProbed(JfFail("Timeout"))
    check("a failed Test shows why on the server screen, with no dialog", m.step = "server" and m.serverError.visible and m.nodes.serverErrorDetails.text = "Timed out" and m.shown = invalid and m.stan.cue = "serverFailed")
    check("a failed Test drops a debug preset", m.preset = invalid)
    first = m.serverErrorButtons[0]
    second = m.serverErrorButtons[1]
    check("a network failure offers Retry, focused, then Edit address", first.text = "Retry" and first.focused and first.visible and second.text = "Edit address" and second.visible)
    onServerKey("right")
    first.focused = false
    check("right goes to Edit address", second.focused)
    onServerKey("up")
    second.focused = false
    check("up goes back to Test", m.serverTest.focused)
    onServerKey("down")
    m.serverTest.focused = false
    check("down from Test goes to the first button", first.focused)
    onServerErrorSecond()
    check("the second button edits the address", m.step = "server" and not m.serverError.visible and m.serverAddress.focused)
    onServerTest()
    m.attemptIndex = m.attempts.count() - 1
    onProbed(JfFail("Timeout"))
    calls = m.calls.count()
    onServerErrorFirst()
    check("Retry asks the server again", m.step = "probe" and m.calls.count() = calls + 1)
    check("Stan fiddles with the aerial while testing", m.stan.cue = "serverTesting")
    check("while testing, the screen stays with a focused Cancel", m.server.visible and m.nodes.serverErrorMessage.text = ServerTesting() and m.serverErrorButtons[0].text = ServerCancel() and m.serverErrorButtons[0].focused)
    onServerTest()
    check("Test does nothing while testing", m.calls.count() = calls + 1)
    m.serverAddress.focused = false
    onKeyEvent("up", true)
    check("up reaches the address while testing", m.serverAddress.focused)
    m.serverErrorButtons[0].focused = false
    onKeyEvent("down", true)
    check("down returns to Cancel", m.serverErrorButtons[0].focused)
    m.preset = { address: "a", username: "u", password: "p" }
    m.serverTest.focused = false
    onServerErrorFirst()
    check("Cancel drops a debug preset", m.preset = invalid)
    check("Cancel drops the check and lands on Test", m.step = "server" and m.task = invalid and m.serverTest.focused and not m.serverError.visible and m.stan.cue = "serverIdle")
    onServerTest()
    onServerAddress()
    check("pressing the address while testing cancels and opens the keyboard", m.step = "address" and m.task = invalid)
    onKeyboardClosed()
    onServerTest()
    m.attempts = [m.attempts[0], m.attempts[0]]
    m.attemptIndex = 0
    m.serverErrorButtons[0].focused = false
    onProbed(JfFail("ConnectionRefused"))
    check("the second attempt leaves the focus where it was", m.step = "probe" and m.attemptIndex = 1 and not m.serverErrorButtons[0].focused)
    onProbed(JfOk({ name: "Synthetic", version: { major: 12, minor: 0, patch: 1 } }))
    check("an answering server hides the server screen", m.step = "found" and not m.server.visible)
    check("and Stan has it", m.stan.cue = "serverFound")
    onFoundEdit()
    onServerTest()
    m.attemptIndex = m.attempts.count() - 1
    onProbed(JfFail("TlsUntrusted"))
    check("a certificate failure offers Edit address alone", m.errorActions.count() = 1 and first.text = "Edit address" and not second.visible)
    onServerErrorFirst()
    check("Edit address clears the failure and focuses the address", m.step = "server" and not m.serverError.visible and m.serverAddress.focused)

    reset(release, "https", "media.example.com")
    ' An expired sign-in comes back to the sign-in for the same server, saying why (Fire's SessionEnded).
    m.session = { address: m.address, acknowledgement: m.address }
    sessionExpired()
    check("an expired session is forgotten and the same server asked", m.session = invalid and lastCall() = "publicInfo" and JfAddressBaseUrl(m.address) = "https://media.example.com:8096")
    onProbed(JfOk({ name: "Synthetic" }))
    check("the Quick Connect screen says why", m.step = "qc" and m.nodes.qcEnded.text = "The server no longer accepts this sign-in.")
    onQcCancel()
    startQuickConnect()
    check("after a cancel the line is gone", m.nodes.qcEnded.text = "")

    reset(debug, "https", "192.168.1.10")
    m.session = { address: m.address, acknowledgement: m.address }
    sessionExpired()
    onProbed(JfOk({ name: "Synthetic" }))
    askUsername()
    check("the username dialog says why", m.asked.details = "The server no longer accepts this sign-in.")

    reset(release, "https", "media.example.com")
    m.continueButton = fakeButton()
    m.switchButton = fakeButton()
    check("Signed in: right goes to Switch user", signedInKey("right", true) and m.switchButton.focused)
    check("Signed in: left goes back to Continue", signedInKey("left", true) and m.continueButton.focused)
    check("Signed in: other keys pass on", not signedInKey("back", true) and not signedInKey("right", false))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
