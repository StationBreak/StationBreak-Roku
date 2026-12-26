' Headless tests of source/ui/ServerFoundCopy.bs: the server step's words, Fire's own.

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
    check("title names the server", ServerFoundTitle("Synthetic Server") = "Found Synthetic Server")
    check("version line", ServerFoundVersion({ major: 12, minor: 0, patch: 1 }) = "Jellyfin version 12.0.1")
    check("version with zeros", ServerFoundVersion({ major: 12, minor: 0, patch: 0 }) = "Jellyfin version 12.0.0")
    check("a missing part gives no line", ServerFoundVersion({ major: 12, minor: 0 }) = "")
    check("a non-number part gives no line", ServerFoundVersion({ major: "12", minor: 0, patch: 0 }) = "")
    check("no version gives no line", ServerFoundVersion(invalid) = "")
    check("cleartext, continue and edit words", ServerFoundCleartext() = "Not encrypted (http)" and ServerFoundContinue() = "Continue" and ServerFoundEditAddress() = "Edit address")
    check("the cleartext body in full", CleartextBody(false) = "This address uses http, so nothing sent to it is encrypted. Anyone on the network between this TV and the server could read your sign-in key.")
    check("the fallback cleartext body in full", CleartextBody(true) = "StationBreak couldn" + chr(8217) + "t connect securely, so it tried http. If you continue, anyone on the network between this TV and the server could read your sign-in key.")
    check("cleartext title and buttons", CleartextTitle() = "Connect without encryption?" and CleartextCancel() = "Cancel" and CleartextConnect() = "Connect anyway")
    check("an http address says so", left(CleartextBody(false), 28) = "This address uses http, so n")
    check("both name the sign-in key, not a password", instr(1, CleartextBody(false), "your sign-in key") > 0 and instr(1, CleartextBody(true), "your sign-in key") > 0)
    check("a fallback says https was tried", instr(1, CleartextBody(true), "so it tried http") > 0)
    check("the phone tip names the Roku app", ServerPhoneTip() = "Tip: you can type with your phone, using the keyboard in the Roku mobile app.")
    check("server screen words", ServerStepMarker() = "Step 1 of 3" and ServerHeadline() = "Connect to your Jellyfin server" and ServerAddressLabel() = "Server address" and ServerTest() = "Test")
    check("server screen help and hint", ServerHelp() = "Use the address you open Jellyfin with in a web browser." and ServerAddressHint() = "For example, 192.168.1.20:8096 or media.example.com")
    check("blank address message", ServerBlankMessage() = "Type your server" + chr(8217) + "s address, then choose Test.")
    check("an unlisted failure reads as something unexpected, with Retry", ServerFailure("TransportUnsafe").details = "Unknown error" and ServerFailure("TransportUnsafe").actions.count() = 1 and ServerFailure("TransportUnsafe").actions[0] = "retry")
    ' Each kind's details line and buttons, as Fire's ErrorCopy table has them.
    both = "retry,edit"
    expected = {
        DnsFailure: ["Name lookup failed", both], ConnectionRefused: ["Connection refused", both], NetworkUnreachable: ["Network unreachable", both], Timeout: ["Timed out", both],
        NotJellyfin: ["Not a Jellyfin server", "edit"], UnsupportedVersion: ["Server version too old", "edit"], ServerNotSetUp: ["Server setup not finished", "retry"], Redirected: ["Redirect not followed", "edit"],
        InvalidAddress: ["Address not valid", "edit"], TlsUntrusted: ["Certificate not trusted", "edit"], TlsHostnameMismatch: ["Certificate name mismatch", "edit"], TlsCertificateExpired: ["Certificate expired", "edit"],
        TlsCertificateNotYetValid: ["Certificate not yet valid", "edit"], TlsCertificateChanged: ["Certificate changed", "edit"], TlsHandshakeFailed: ["Secure connection failed", "edit"],
        NotTls: ["Server did not speak TLS", "edit"], ServerError: ["Server error", "retry"], NotFound: ["Not found", "edit"], HttpForbidden: ["Forbidden", "edit"], HttpUnauthorized: ["Unauthorized", "edit"], Blank: ["Address is empty", ""],
        CleartextNotConfirmed: ["Unencrypted connection not confirmed", "edit"], SessionExpired: ["Session expired", "edit"], ServerMismatch: ["Server changed", "edit"],
        QuickConnectDisabled: ["Quick Connect disabled", "edit"], QuickConnectExpired: ["Quick Connect code expired", ""], QuickConnectDenied: ["Quick Connect declined", ""]
    }
    for each reason in expected
        failure = ServerFailure(reason)
        check(reason + " has its own details and buttons", failure.details = expected[reason][0] and failure.actions.join(",") = expected[reason][1] and failure.message <> "")
    end for
    ' Every message word for word: Fire's error_*_message strings. The old server's version is checked below.
    q = chr(8217)
    messages = {
        DnsFailure: "This TV can" + q + "t find a server with that name. Check the spelling, or try the server" + q + "s IP address.",
        ConnectionRefused: "Nothing is accepting connections at that address. Check the port, and that Jellyfin is running.",
        NetworkUnreachable: "This TV can" + q + "t reach the network. Check its Wi-Fi or Ethernet connection.",
        Timeout: "The server didn" + q + "t answer in time. Check that it is turned on and on the same network.",
        NotJellyfin: "Something answered, but it doesn" + q + "t look like Jellyfin. Check the address and the port.",
        ServerNotSetUp: "This Jellyfin server hasn" + q + "t finished its first-time setup. Finish setup in a web browser, then try again.",
        Redirected: "The server sent StationBreak to another address. Enter the address you use in a web browser.",
        InvalidAddress: "That doesn" + q + "t look like a server address. Use a name or an IP address, with a port if the server needs one.",
        TlsUntrusted: "This TV doesn" + q + "t trust the server" + q + "s security certificate.",
        TlsHostnameMismatch: "The server" + q + "s security certificate is for a different name than the one you typed.",
        TlsCertificateExpired: "The server" + q + "s security certificate has expired, or this TV" + q + "s date and time are wrong. Renew the certificate on the server, or check the TV" + q + "s date and time.",
        TlsCertificateNotYetValid: "The server" + q + "s security certificate isn" + q + "t valid yet. Check this TV" + q + "s date and time, and the server" + q + "s.",
        TlsCertificateChanged: "The server" + q + "s security certificate is different from the one this TV trusted before, and it can" + q + "t be verified. Check the certificate on the server.",
        TlsHandshakeFailed: "This TV could not set up a secure connection. The server may use security settings this TV can" + q + "t use.",
        NotTls: "That address starts with https, but the server isn" + q + "t using encryption on that port. Check the port.",
        ServerError: "The server reported a problem. Wait a moment, then try again.",
        NotFound: "The server answered, but not with what StationBreak expected. Check the address.",
        HttpForbidden: "The server refused this sign-in. Ask whoever runs it to check that this account and this TV are allowed.",
        HttpUnauthorized: "Wrong username or password. Check both, then sign in.",
        UnsupportedVersion: "This Jellyfin server is too old. StationBreak needs 12.0 or newer, so the server needs updating.",
        Blank: "Type your server" + q + "s address, then choose Test.",
        CleartextNotConfirmed: "This address needs your confirmation before connecting without encryption.",
        SessionExpired: "The server no longer accepts this sign-in.",
        ServerMismatch: "The server at this address is not the one you signed in to before.",
        QuickConnectDisabled: "Quick Connect is turned off on this server. Sign in with your username and password instead.",
        QuickConnectExpired: "The code ran out of time before it was approved. Choose Quick Connect to get a new one.",
        QuickConnectDenied: "The sign-in was declined on the other device. Choose Quick Connect to get a new code."
    }
    check("every kind with details has a pinned message", messages.count() = expected.count())
    for each reason in messages
        check(reason + " reads word for word", ServerFailure(reason).message = messages[reason])
    end for
    check("an old server's version is named, as Fire", ServerFailure("UnsupportedVersion", { major: 10, minor: 11, patch: 2 }).message = "This Jellyfin server is version 10.11.2. StationBreak needs 12.0 or newer, so the server needs updating.")
    check("a version that cannot be read is left out", ServerFailure("UnsupportedVersion", { major: "x" }).message = messages.UnsupportedVersion)
    check("an unlisted failure's message", ServerFailure("TransportUnsafe").message = "Something unexpected went wrong. Try again.")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
