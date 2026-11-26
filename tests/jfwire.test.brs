' Headless test for src/source/jellyfin/JfWire.bs and JfItemsWire.bs: the response parsers. Ported from the Vega wire, probeChecks,
' itemWire, seriesWire, playbackWire and authenticator tests and the reference's decode tests, on synthetic recorded answers.
' Every id, name, token and secret below is made up. A backtick in a fixture is a double quote (as in the other tests).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function jq(text as string) as string
    return text.replace("`", chr(34))
end function

' n copies of `unit`, built by doubling. Not String(n, unit): on a Roku String() returns "" for a large n.
function repeatText(n as integer, unit as string) as string
    out = ""
    piece = unit
    remaining = n
    while remaining > 0
        if remaining mod 2 = 1
            out = out + piece
        end if
        remaining = remaining \ 2
        if remaining > 0
            piece = piece + piece
        end if
    end while
    return out
end function

function resp(body as string) as object
    return { status: 200, headers: {}, body: jq(body) }
end function

function respStatus(status as integer, body as string) as object
    return { status: status, headers: {}, body: jq(body) }
end function

' A failure that is exactly `kind`, and whose text holds none of the `leaks` (token-shaped strings, host names, ids).
sub fails(name as string, r as object, kind as string)
    good = not r.ok and JfSame(r.reason, kind)
    if good
        text = FormatJson(r)
        for each leak in ["TOKENSHAPED", "hunter2", "media.example", "0123456789abcdef", "SECRETPW", "Zq9"]
            if instr(1, text, leak) > 0
                good = false
            end if
        end for
    end if
    check(name, good)
end sub

function LIB() as string
    return "0123456789abcdef0123456789abcdef"
end function

function tok() as string
    return "TOKENSHAPED-abcdef0123456789abcdef0123456789"
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- Sign-in ----
    good = "{`User`:{`Id`:`FEDCBA98-7654-3210-FEDC-BA9876543210`,`Name`:`someone`,`Policy`:{`IsAdministrator`:false}},`AccessToken`:`" + tok() + "`,`ServerId`:`srv_01-ab`}"
    r = JfParseAuthResult(resp(good))
    check("a sign-in answer", r.ok and JfSame(r.value.userId, "fedcba9876543210fedcba9876543210") and JfSame(r.value.accessToken, tok()) and JfSame(r.value.serverId, "srv_01-ab") and r.value.isAdministrator = false)
    r = JfParseAuthResult(resp(Replace(good, "false", "true")))
    check("an administrator is reported, not refused", r.ok and r.value.isAdministrator = true)
    check("no policy is not an administrator", JfParseAuthResult(resp("{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:`t`,`ServerId`:`s`}")).value.isAdministrator = false)
    check("a policy that says 1 is not an administrator", JfParseAuthResult(resp("{`User`:{`Id`:`" + LIB() + "`,`Policy`:{`IsAdministrator`:1}},`AccessToken`:`t`,`ServerId`:`s`}")).value.isAdministrator = false)
    check("a policy that says the text true is not an administrator", JfParseAuthResult(resp("{`User`:{`Id`:`" + LIB() + "`,`Policy`:{`IsAdministrator`:`true`}},`AccessToken`:`t`,`ServerId`:`s`}")).value.isAdministrator = false)
    check("a policy that is not an object is none", JfParseAuthResult(resp("{`User`:{`Id`:`" + LIB() + "`,`Policy`:5},`AccessToken`:`t`,`ServerId`:`s`}")).ok)
    check("unknown fields are ignored", JfParseAuthResult(resp("{`User`:{`Id`:`" + LIB() + "`,`X`:[1,2]},`AccessToken`:`t`,`ServerId`:`s`,`Y`:{}}")).ok)
    bads = [
        "{}", "[]", "5", "null", "{`User`:5,`AccessToken`:`t`,`ServerId`:`s`}", "{`User`:{},`AccessToken`:`t`,`ServerId`:`s`}",
        "{`User`:{`Id`:5},`AccessToken`:`t`,`ServerId`:`s`}", "{`User`:{`Id`:`not-an-id`},`AccessToken`:`t`,`ServerId`:`s`}",
        "{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:5,`ServerId`:`s`}", "{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:`t`,`ServerId`:5}",
        "{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:``,`ServerId`:`s`}", "{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:`t`}",
        "{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:`t`,`ServerId`:`a/b`}", "{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:`t`,`ServerId`:``}",
        "{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:`" + repeatText(1025, "t") + "`,`ServerId`:`s`}", "not json at all", "", "   ", "<html>" + tok() + "</html>", "{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:`TOKENSHAPED-1`,"
    ]
    for each b in bads
        fails("a bad sign-in answer is NotJellyfin: " + left(b, 30), JfParseAuthResult(resp(b)), "NotJellyfin")
    end for
    check("a 1024-character token is kept", JfParseAuthResult(resp("{`User`:{`Id`:`" + LIB() + "`},`AccessToken`:`" + repeatText(1024, "t") + "`,`ServerId`:`s`}")).ok)
    fails("a 401 to a sign-in is a wrong password", JfParseAuthResult(respStatus(401, "{`AccessToken`:`" + tok() + "`}")), "HttpUnauthorized")
    fails("a 403 to a sign-in", JfParseAuthResult(respStatus(403, "")), "HttpForbidden")
    fails("a 500 to a sign-in", JfParseAuthResult(respStatus(500, "TOKENSHAPED")), "ServerError")
    fails("a redirect to a sign-in", JfParseAuthResult(respStatus(307, "")), "Redirected")
    fails("an oversized sign-in answer", JfParseAuthResult({ status: 200, headers: {}, body: "", tooLarge: true }), "ServerError")
    fails("a sign-in body over the cap", JfParseAuthResult({ status: 200, headers: {}, body: "{}", bodyBytes: JfMaxBodyBytes() + 1 }), "ServerError")
    fails("no response at all", JfParseAuthResult(invalid), "Unknown")

    me = JfParseUserMe(resp("{`Id`:`" + LIB() + "`,`Policy`:{`IsAdministrator`:true}}"))
    check("users me", me.ok and JfSame(me.value.userId, LIB()) and me.value.isAdministrator = true)
    fails("users me with a 401 is an expired session", JfParseUserMe(respStatus(401, "")), "SessionExpired")
    fails("users me with no id", JfParseUserMe(resp("{}")), "NotJellyfin")
    fails("users me with a bad id", JfParseUserMe(resp("{`Id`:`x`}")), "NotJellyfin")

    ' ---- Quick Connect ----
    check("quick connect enabled", JfParseQuickConnectEnabled(resp("true")).value = true and JfParseQuickConnectEnabled(resp(" false ")).value = false)
    fails("quick connect enabled with another body", JfParseQuickConnectEnabled(resp("1")), "NotJellyfin")
    fails("quick connect enabled with an object", JfParseQuickConnectEnabled(resp("{`a`:1}")), "NotJellyfin")
    fails("quick connect enabled with a 401", JfParseQuickConnectEnabled(respStatus(401, "")), "HttpUnauthorized")
    r = JfParseQuickConnectInitiate(resp("{`Secret`:`" + tok() + "`,`Code`:`123456`,`DeviceId`:`d`}"))
    check("a quick connect request", r.ok and JfSame(r.value.secret, tok()) and JfSame(r.value.code, "123456"))
    for each code in ["1234", "1234567890"]
        check("a code of " + code, JfParseQuickConnectInitiate(resp("{`Secret`:`s`,`Code`:`" + code + "`}")).ok)
    end for
    for each code in ["123", "12345678901", "12a456", "", "12 456", "<b>1234</b>", "١٢٣٤٥٦"]
        fails("a bad code [" + code + "]", JfParseQuickConnectInitiate(resp("{`Secret`:`s`,`Code`:`" + code + "`}")), "NotJellyfin")
    end for
    fails("a quick connect request with no secret", JfParseQuickConnectInitiate(resp("{`Code`:`123456`}")), "NotJellyfin")
    fails("a quick connect request with an empty secret", JfParseQuickConnectInitiate(resp("{`Secret`:``,`Code`:`123456`}")), "NotJellyfin")
    fails("a quick connect request with a numeric code", JfParseQuickConnectInitiate(resp("{`Secret`:`s`,`Code`:123456}")), "NotJellyfin")
    fails("quick connect off, answered with a 401", JfParseQuickConnectInitiate(respStatus(401, "")), "QuickConnectDisabled")
    fails("quick connect off, answered with a 403", JfParseQuickConnectInitiate(respStatus(403, "")), "QuickConnectDisabled")
    fails("quick connect initiate with a 500", JfParseQuickConnectInitiate(respStatus(500, "")), "ServerError")
    check("a poll that is approved", JfParseQuickConnectPoll(resp("{`Authenticated`:true,`Secret`:`s`}")).value = true)
    check("a poll that is pending", JfParseQuickConnectPoll(resp("{`Authenticated`:false}")).value = false)
    check("a poll with no flag is pending", JfParseQuickConnectPoll(resp("{}")).value = false)
    check("a poll that says the text true is pending", JfParseQuickConnectPoll(resp("{`Authenticated`:`true`}")).value = false)
    fails("a poll that is not JSON", JfParseQuickConnectPoll(resp("pending")), "NotJellyfin")
    fails("a poll that is gone", JfParseQuickConnectPoll(respStatus(404, "")), "NotFound")

    ' ---- The probe ----
    info = "{`ServerName`:`Home Server`,`Version`:`12.1.3`,`Id`:`" + LIB() + "`,`ProductName`:`Jellyfin Server`,`StartupWizardCompleted`:true,`LocalAddress`:`http://x`}"
    r = JfParsePublicInfo(resp(info))
    check("a public info answer", r.ok and JfSame(r.value.name, "Home Server") and JfSame(r.value.id, LIB()) and r.value.version.major = 12 and r.value.version.minor = 1 and r.value.version.patch = 3)
    check("a later major is allowed", JfParsePublicInfo(resp(Replace(info, "12.1.3", "13.0.0"))).ok)
    check("a build suffix is dropped", JfParsePublicInfo(resp(Replace(info, "12.1.3", "12.0.0.4-beta+x"))).value.version.patch = 0)
    check("a short version is read", JfParsePublicInfo(resp(Replace(info, "12.1.3", "12"))).value.version.minor = 0)
    r = JfParsePublicInfo(resp(Replace(info, "12.1.3", "11.9.9")))
    check("an old server is unsupported, with its version", not r.ok and r.reason = "UnsupportedVersion" and r.found.major = 11 and r.found.minor = 9)
    fails("10.8 is unsupported", JfParsePublicInfo(resp(Replace(info, "12.1.3", "10.8.13"))), "UnsupportedVersion")
    fails("a server that is not set up", JfParsePublicInfo(resp(Replace(info, "true", "false"))), "ServerNotSetUp")
    fails("another product", JfParsePublicInfo(resp(Replace(info, "Jellyfin Server", "Emby Server"))), "NotJellyfin")
    fails("a product in another case is another product", JfParsePublicInfo(resp(Replace(info, "Jellyfin Server", "jellyfin server"))), "NotJellyfin")
    fails("an unreadable version", JfParsePublicInfo(resp(Replace(info, "12.1.3", "abc"))), "NotJellyfin")
    fails("a version with a leading word", JfParsePublicInfo(resp(Replace(info, "12.1.3", "v12.1.3"))), "NotJellyfin")
    fails("a version with ten digits", JfParsePublicInfo(resp(Replace(info, "12.1.3", "1234567890.0.0"))), "NotJellyfin")
    fails("a blank id", JfParsePublicInfo(resp(Replace(info, LIB(), ""))), "NotJellyfin")
    fails("an id with a slash", JfParsePublicInfo(resp(Replace(info, LIB(), "a/b"))), "NotJellyfin")
    fails("a wizard flag that is not a Boolean", JfParsePublicInfo(resp(Replace(info, "true", "`true`"))), "NotJellyfin")
    fails("a missing field", JfParsePublicInfo(resp("{`ServerName`:`x`,`Version`:`12.0.0`,`Id`:`a`,`ProductName`:`Jellyfin Server`}")), "NotJellyfin")
    fails("a name that is not text", JfParsePublicInfo(resp(Replace(info, "`Home Server`", "5"))), "NotJellyfin")
    fails("a 404 means something else is there", JfParsePublicInfo(respStatus(404, "")), "NotJellyfin")
    fails("a probe body that is not JSON", JfParsePublicInfo(resp("<html>" + tok() + "</html>")), "NotJellyfin")
    fails("a probe answer past the cap is not a system info", JfParsePublicInfo({ status: 200, headers: {}, body: "", tooLarge: true }), "NotJellyfin")
    fails("a probe answer past 64 KiB is not a system info", JfParsePublicInfo({ status: 200, headers: {}, body: repeatText(65537, " ") }), "NotJellyfin")
    check("a probe answer at 64 KiB is read", JfParsePublicInfo({ status: 200, headers: {}, body: jq(info) + repeatText(65536 - len(info), " ") }).ok)
    fails("a probe 500 stays a server error", JfParsePublicInfo(respStatus(500, "")), "ServerError")
    fails("a probe 500 past the cap stays a server error", JfParsePublicInfo({ status: 500, headers: {}, body: "", tooLarge: true }), "ServerError")
    fails("a probe 401", JfParsePublicInfo(respStatus(401, "")), "HttpUnauthorized")
    fails("a probe redirect", JfParsePublicInfo(respStatus(302, "")), "Redirected")
    r = JfParsePublicInfo(resp(Replace(info, "Home Server", "A\u202eB\nC\u200b  ")))
    check("a server name is cleaned", r.ok and JfSame(r.value.name, "AB" + " " + "C"))
    check("a blank server name falls back", JfSame(JfParsePublicInfo(resp(Replace(info, "Home Server", "  "))).value.name, "Jellyfin server"))
    check("a long server name is cut", len(JfParsePublicInfo(resp(Replace(info, "Home Server", String(500, "n")))).value.name) = 128)

    ' ---- Libraries ----
    views = "{`Items`:[{`Id`:`" + LIB() + "`,`Name`:`Films`,`CollectionType`:`movies`},{`Id`:`11111111-1111-1111-1111-111111111111`,`Name`:`Shows`,`CollectionType`:`tvshows`},{`Id`:`22222222222222222222222222222222`,`Name`:`Mixed`},{`Id`:`33333333333333333333333333333333`,`Name`:`Songs`,`CollectionType`:`music`},{`Id`:`" + UCase(LIB()) + "`,`Name`:`Again`,`CollectionType`:`movies`},{`Id`:`44444444444444444444444444444444`,`Name`:`Home`,`CollectionType`:`homevideos`},{`Id`:`55555555555555555555555555555555`,`CollectionType`:`musicvideos`},{`Id`:`66666666666666666666666666666666`,`Name`:`Lists`,`CollectionType`:`playlists`}],`TotalRecordCount`:8}"
    r = JfParseLibraries(resp(views))
    check("libraries are the video ones", r.ok and r.value.count() = 5)
    check("library ids are canonical, in the server's order", r.ok and JfSame(r.value[0].id, LIB()) and JfSame(r.value[1].id, "11111111111111111111111111111111") and JfSame(r.value[2].id, "22222222222222222222222222222222"))
    check("library kinds", r.value[0].kind = "movies" and r.value[1].kind = "tvshows" and r.value[2].kind = "mixed" and r.value[3].kind = "homevideos" and r.value[4].kind = "musicvideos")
    check("a library listed twice is listed once, as first named", r.value[0].name = "Films")
    check("a library with no name is called Library", JfSame(r.value[4].name, "Library"))
    check("a music library is left out", r.value.count() = 5)
    ' The kinds JfLibraryKind gives are exactly the kinds core/LibraryDefaults knows (one vocabulary, two owners that must agree).
    ' (A view with no collection type is "mixed"; every other kind is its own collection type.)
    check("JfLibraryKind gives mixed for no type", JfLibraryKind(invalid) = "mixed")
    for each kind in LibraryKinds()
        if kind <> "mixed"
            check("JfLibraryKind gives the kind " + kind, JfLibraryKind(kind) = kind)
        end if
    end for
    for each other in ["music", "books", "podcasts", "Movies", "boxsets", "playlists"]
        check("JfLibraryKind leaves out " + other, JfLibraryKind(other) = invalid)
    end for
    for each library in r.value
        check("a parsed kind is a known kind", RulesNameIn(library.kind, LibraryKinds()))
    end for
    fails("a library with a bad id fails the answer", JfParseLibraries(resp("{`Items`:[{`Id`:`nope`,`CollectionType`:`music`}]}")), "NotJellyfin")
    fails("a library with no id fails the answer", JfParseLibraries(resp("{`Items`:[{`Name`:`x`}]}")), "NotJellyfin")
    fails("a library type that is not text fails the answer", JfParseLibraries(resp("{`Items`:[{`Id`:`" + LIB() + "`,`CollectionType`:5}]}")), "NotJellyfin")
    fails("a view that is not an object fails the answer", JfParseLibraries(resp("{`Items`:[5]}")), "NotJellyfin")
    fails("no Items fails the answer", JfParseLibraries(resp("{}")), "NotJellyfin")
    fails("Items that is not a list fails the answer", JfParseLibraries(resp("{`Items`:{}}")), "NotJellyfin")
    check("an empty list is no libraries", JfParseLibraries(resp("{`Items`:[]}")).value.count() = 0)
    check("a null collection type is mixed", JfParseLibraries(resp("{`Items`:[{`Id`:`" + LIB() + "`,`CollectionType`:null}]}")).value[0].kind = "mixed")
    check("a name that is not text is no name", JfSame(JfParseLibraries(resp("{`Items`:[{`Id`:`" + LIB() + "`,`Name`:5,`CollectionType`:`movies`}]}")).value[0].name, "Library"))
    check("a name is cleaned", JfSame(JfParseLibraries(resp("{`Items`:[{`Id`:`" + LIB() + "`,`Name`:`A\u202eB`,`CollectionType`:`movies`}]}")).value[0].name, "AB"))
    fails("a library 401 is an expired session", JfParseLibraries(respStatus(401, "")), "SessionExpired")

    ' ---- A status that is not a number fails closed (security review) ----
    fails("a quick connect initiate with a text status", JfParseQuickConnectInitiate({ status: "401", headers: {}, body: "{}" }), "Unknown")
    fails("a quick connect initiate with no status", JfParseQuickConnectInitiate({ headers: {}, body: "{}" }), "Unknown")
    fails("a probe with a text status", JfParsePublicInfo({ status: "404", headers: {}, body: "{}" }), "Unknown")
    fails("a probe with a float status", JfParsePublicInfo({ status: 404.5, headers: {}, body: "{}" }), "Unknown")
    check("a quick connect initiate 401 is still QuickConnectDisabled", not JfParseQuickConnectInitiate(respStatus(401, "")).ok and JfParseQuickConnectInitiate(respStatus(401, "")).reason = "QuickConnectDisabled")

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub

' Text with every `from` replaced by `to`.
function Replace(text as string, from as string, replacement as string) as string
    return text.replace(from, replacement)
end function
