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
    check("server screen words", ServerStepMarker() = "Step 1 of 3" and ServerHeadline() = "Connect to your Jellyfin server" and ServerAddressLabel() = "Server address" and ServerTest() = "Test")
    check("server screen help and hint", ServerHelp() = "Use the address you open Jellyfin with in a web browser." and ServerAddressHint() = "For example, 192.168.1.20:8096 or media.example.com")
    check("blank address message", ServerBlankMessage() = "Type your server" + chr(8217) + "s address, then choose Test.")
    check("an unlisted failure reads as something unexpected, with Retry", ServerFailure("TransportUnsafe").details = "Unknown error" and ServerFailure("TransportUnsafe").actions.count() = 1 and ServerFailure("TransportUnsafe").actions[0] = "retry")
    for each reason in ["DnsFailure", "ConnectionRefused", "NetworkUnreachable", "Timeout", "NotJellyfin", "UnsupportedVersion", "ServerNotSetUp", "Redirected", "InvalidAddress", "TlsUntrusted", "TlsHostnameMismatch", "TlsCertificateExpired", "TlsCertificateNotYetValid", "TlsCertificateChanged", "TlsHandshakeFailed", "NotTls", "ServerError", "NotFound", "HttpForbidden"]
        failure = ServerFailure(reason)
        check(reason + " has its own words and a way on", failure.details <> "Unknown error" and failure.message <> "" and failure.actions.count() > 0)
    end for

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
