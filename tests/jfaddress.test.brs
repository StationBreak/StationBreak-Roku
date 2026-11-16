' Headless test for src/source/jellyfin/JfAddress.bs: host classification, address parsing and the cleartext rules (ADR-0014).
' Cases are ported from HostClassifierTest.kt, ServerAddressTest.kt and the Vega addressParser tests. All hosts are synthetic
' (example names and documentation or private ranges); nothing here is a real server.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' The candidate of `text`, or invalid when it is refused.
function candidateOf(text as dynamic) as dynamic
    r = JfParseAddress(text)
    if r.ok
        return r.value
    end if
    return invalid
end function

sub refused(text as dynamic, name as string)
    r = JfParseAddress(text)
    check("refuses " + name, not r.ok and r.reason = "InvalidAddress" and r.count() = 2)
end sub

sub accepted(text as string, scheme as dynamic, host as string, port as dynamic, subpath as string)
    c = candidateOf(text)
    good = type(c) = "roAssociativeArray"
    if good
        good = JfSame(c.host, host) and JfSame(c.subpath, subpath)
        if scheme = invalid
            good = good and c.scheme = invalid
        else
            good = good and c.scheme <> invalid and JfSame(c.scheme, scheme)
        end if
        if port = invalid
            good = good and c.port = invalid
        else
            good = good and c.port <> invalid and c.port = port
        end if
    end if
    check("accepts " + text, good)
end sub

sub klass(host as string, expected as string)
    check("class of " + host + " is " + expected, JfHostClass(host) = expected)
end sub

sub main()
    m.total = 0
    m.failed = 0

    ' ---- Host classification (HostClassifierTest.kt) ----
    for each h in ["10.0.0.1", "10.255.255.255", "172.16.0.1", "172.31.255.255", "192.168.1.10", "169.254.1.1", "127.0.0.1", "127.255.255.254"]
        klass(h, "private")
    end for
    for each h in ["172.15.255.255", "172.32.0.1", "11.0.0.1", "192.167.1.1", "192.169.0.1", "100.64.0.1", "100.127.255.255", "8.8.8.8", "169.253.0.1"]
        klass(h, "public")
    end for
    for each h in ["fc00::1", "fd12:3456::1", "fdff::1", "fe80::1", "febf::1", "::1"]
        klass(h, "private")
    end for
    for each h in ["2001:db8::1", "fec0::1", "fe7f::1", "fbff::1", "::2"]
        klass(h, "public")
    end for
    for each h in ["nas", "jellyfin", "media.local", "nas.home.arpa", "a.b.local", "_jf", "a-b"]
        klass(h, "private")
    end for
    for each h in ["media.example.com", "ai.", "local.example", "nas.localx", "example.com", "home.arpa.example", "xn--bcher-kva.example"]
        klass(h, "public")
    end for
    klass("::ffff:10.0.0.1", "private")
    klass("::ffff:192.168.1.1", "private")
    klass("::ffff:8.8.8.8", "public")
    klass("::ffff:127.0.0.1", "private")
    klass("::ffff:0.0.0.0", "invalid")
    klass("::ffff:224.0.0.1", "invalid")
    for each h in ["0.0.0.0", "0.1.2.3", "224.0.0.1", "239.255.255.255", "255.255.255.255", "::", "ff02::1", "ff00::"]
        klass(h, "invalid")
    end for
    for each h in ["127.1", "0x7f.1", "0x7f.0.0.1", "2130706433", "0177.0.0.1", "010.0.0.1", "10.0.0.01", "1.2.3", "1.2.3.4.5", "256.1.1.1", "1.2.3.", "0x", "1.2.3.0x1"]
        klass(h, "invalid")
    end for
    for each h in ["", ".", "a..b", ".a", "-a", "a-", "a b", "a_b-", "ex ample", "[::1]", "::g", "1::2::3", "1:2:3:4:5:6:7:8:9", ":::", "12345::1", "a/b", "a%20b"]
        klass(h, "invalid")
    end for
    klass("1:2:3:4:5:6:7:8", "public")
    klass("1:2:3:4:5:6:1.2.3.4", "public")
    klass("::1.2.3.4", "public")
    ' A dotted IPv4 closes either side of the "::" in the reference's grouping, so this is a valid (public) literal.
    klass("1.2.3.4::1", "public")
    klass(string(64, "a"), "invalid")
    klass(string(63, "a"), "private")
    klass("a." + string(63, "b") + ".c", "public")
    klass("a." + string(64, "b") + ".c", "invalid")
    check("class of a non-text is invalid", JfHostClass(5) = "invalid" and JfHostClass(invalid) = "invalid")
    check("class of a host with a line break is invalid", JfHostClass("nas" + chr(10)) = "invalid")

    ' ---- Parsing what a user types ----
    accepted("media.example.com", invalid, "media.example.com", invalid, "")
    accepted("192.168.1.10:8096", invalid, "192.168.1.10", 8096, "")
    accepted("http://192.168.1.10", "http", "192.168.1.10", invalid, "")
    accepted("HTTPS://Media.Example.COM:8920", "https", "media.example.com", 8920, "")
    accepted("  https://media.example.com  ", "https", "media.example.com", invalid, "")
    accepted("https://media.example.com/jellyfin", "https", "media.example.com", invalid, "/jellyfin")
    accepted("https://media.example.com/jellyfin/", "https", "media.example.com", invalid, "/jellyfin")
    accepted("https://media.example.com/a/b///", "https", "media.example.com", invalid, "/a/b")
    accepted("https://media.example.com/a//b", "https", "media.example.com", invalid, "/a//b")
    accepted("https://media.example.com/a=b", "https", "media.example.com", invalid, "/a=b")
    accepted("http://[fd00::1]:8096", "http", "fd00::1", 8096, "")
    accepted("[::1]", invalid, "::1", invalid, "")
    accepted("https://media.example.com/web/index.html", "https", "media.example.com", invalid, "")
    accepted("https://media.example.com/web/", "https", "media.example.com", invalid, "")
    accepted("https://media.example.com/web", "https", "media.example.com", invalid, "")
    accepted("https://media.example.com/WEB/Index.html", "https", "media.example.com", invalid, "")
    accepted("https://media.example.com/jellyfin/web/index.html", "https", "media.example.com", invalid, "/jellyfin")
    accepted("https://media.example.com/jellyfin/web/", "https", "media.example.com", invalid, "/jellyfin")
    accepted("https://media.example.com/web/index.html#/home", "https", "media.example.com", invalid, "")
    accepted("https://media.example.com/jf?x=1#frag", "https", "media.example.com", invalid, "/jf")
    accepted("https://media.example.com?x=1", "https", "media.example.com", invalid, "")
    accepted("https://media.example.com:443", "https", "media.example.com", 443, "")
    accepted("http://nas:8096", "http", "nas", 8096, "")
    accepted("http://ai.:8096", "http", "ai.", 8096, "")
    accepted("http://media.example.com./x", "http", "media.example.com", invalid, "/x")
    accepted("xn--bcher-kva.example", invalid, "xn--bcher-kva.example", invalid, "")
    accepted("http://nas.example/%7Euser/a%20b", "http", "nas.example", invalid, "/%7Euser/a%20b")
    accepted("10.0.0.1", invalid, "10.0.0.1", invalid, "")
    accepted("http://nas:00080", "http", "nas", 80, "")
    accepted("http://nas:65535", "http", "nas", 65535, "")

    ' ---- Refusals ----
    refused("", "empty")
    refused("   ", "blank")
    refused(invalid, "invalid")
    refused(5, "a number")
    refused({}, "an object")
    for each t in ["ftp://host", "ws://host", "file:///etc/passwd", "javascript://host", "tcp://host:8096", "://host", "htt://host"]
        refused(t, t)
    end for
    for each t in ["user:pass@media.example.com", "https://user:pass@media.example.com", "http://user@host/", "x@y", "http://@host"]
        refused(t, "user-info")
    end for
    for each t in ["host:0", "host:65536", "host:-1", "host:abc", "host:99999999999", "http://host:80x", "host:", "host:99999", "host:1234567890123456", "[::1]:", "[::1]x"]
        refused(t, "bad port " + t)
    end for
    for each t in ["ho st", "host name:8096", "http://[fd00::1", "http://[::g]:80", "a b/c", "<script>", "[nas.local]", "http://", "https:///path", ":8096", "ho_st!", "a..b", "-a.example", "a.example-"]
        refused(t, "malformed host " + t)
    end for
    for each t in ["[fe80::1%25eth0]:8096", "[fe80::1%eth0]", "http://[fe80::1%25en0]/"]
        refused(t, "zone id")
    end for
    for each t in ["127.1", "0x7f.1", "0x7f.0.0.1", "0x7f000001", "2130706433", "017700000001", "0177.0.0.1", "010.0.0.1", "10.0.0.01", "1.2.3", "1.2.3.4.5", "256.1.1.1", "300.300.300.300", "%31%32%37.0.0.1", "1.2.3.", "http://0x7f.1"]
        refused(t, "numeric spelling " + t)
    end for
    for each t in ["0.0.0.0", "0.1.2.3", "224.0.0.1", "239.255.255.255", "255.255.255.255", "[::]", "[ff02::1]"]
        refused(t, "reserved " + t)
    end for
    refused("media.example.com..", "two trailing dots")
    refused("http://nas.example/b" + chr(233), "non-ASCII path")
    refused("b" + chr(252) + "cher.example", "non-ASCII host")
    refused("http://nas.example/a" + chr(10) + "b", "line break")
    refused("http://nas.example/a" + chr(9) + "b", "tab")
    refused("http://nas\x.example", "backslash in the host")
    refused("http://nas:8096/a\b", "backslash in the path")
    refused("http://nas:8096/../etc", "dot segment")
    refused("http://nas:8096/a/./b", "single dot segment")
    refused("http://nas:8096/a/%2e%2e/b", "encoded dot segments")
    refused("http://nas:8096/a/%2E/b", "encoded dot segment")
    refused("http://nas:8096/a/..", "trailing dot segment")
    refused("http://nas:8096/a%zz", "bad escape")
    refused("http://nas:8096/a%2", "short escape")
    refused("http://nas:8096/a%", "bare percent")
    for each t in ["%00", "%0a", "%2f", "%5C", "%3f", "%23", "%7f", "%1F"]
        refused("http://nas:8096/a" + t, "escape " + t)
    end for
    refused(string(2049, "a"), "too long input")
    refused("http://" + string(254, "a") + ".example", "too long host")
    refused("http://" + string(300, "a") + ".b.c", "overlong label")

    ' ---- The failure never repeats the input ----
    secret = "https://user:hunter2-Zq9@media.example.com"
    r = JfParseAddress(secret)
    check("the reason holds no input", not r.ok and instr(1, r.reason, "hunter2") = 0 and instr(1, r.reason, "media") = 0 and r.reason = "InvalidAddress")

    ' ---- Addresses (ServerAddress.kt) ----
    c = candidateOf("192.168.1.10:8096")
    a = JfAddressAt(c, "http")
    check("a typed port wins", a.ok and a.value.port = 8096 and a.value.scheme = "http" and a.value.viaFallback = false)
    c = candidateOf("192.168.1.10")
    check("no typed port gives the scheme's own: http 80", JfAddressAt(c, "http").value.port = 80)
    check("no typed port gives the scheme's own: https 443", JfAddressAt(c, "https").value.port = 443)
    check("no scheme typed gives no explicit address", JfCandidateExplicit(c) = invalid)
    check("a typed scheme gives the explicit address", JfCandidateExplicit(candidateOf("http://nas:81")).port = 81)
    ok1 = JfServerAddress("https", "media.example.com", 443, "", false)
    check("an address builds", ok1.ok)
    check("an upper-case host is refused", not JfServerAddress("https", "Media.Example.com", 443, "", false).ok)
    check("an empty host is refused", not JfServerAddress("https", "", 443, "", false).ok)
    check("a host with = is refused", not JfServerAddress("https", "a=b.example", 443, "", false).ok)
    check("an unusable host is refused", not JfServerAddress("https", "127.1", 443, "", false).ok)
    check("port 0 is refused", not JfServerAddress("https", "nas", 0, "", false).ok)
    check("port 65536 is refused", not JfServerAddress("https", "nas", 65536, "", false).ok)
    check("a port that is not a whole number is refused", not JfServerAddress("https", "nas", "80", "", false).ok)
    check("a scheme that is not http(s) is refused", not JfServerAddress("ftp", "nas", 80, "", false).ok)
    check("a subpath without a leading slash is refused", not JfServerAddress("https", "nas", 443, "jf", false).ok)
    check("a subpath with a trailing slash is refused", not JfServerAddress("https", "nas", 443, "/jf/", false).ok)
    check("a subpath with a control character is refused", not JfServerAddress("https", "nas", 443, "/j" + chr(10) + "f", false).ok)
    check("a subpath segment with a tab or a line feed is refused by JfSubpathOf itself", JfSubpathOf("/jf" + chr(9) + "x") = invalid and JfSubpathOf("/a/.." + chr(10)) = invalid)
    check("JfSubpathOf refuses a space, DEL or raw non-ASCII, and keeps a percent-encoded segment", JfSubpathOf("/a b") = invalid and JfSubpathOf("/a" + chr(127)) = invalid and JfSubpathOf("/caf" + chr(233)) = invalid and JfSubpathOf("/caf%C3%A9") = "/caf%C3%A9")
    check("a non-boolean viaFallback is refused", not JfServerAddress("https", "nas", 443, "", "no").ok)
    check("a non-text scheme is refused", not JfServerAddress(invalid, "nas", 443, "", false).ok)

    ' ---- Base URL ----
    base = function(scheme as string, host as string, port as integer, subp as string) as string
        return JfAddressBaseUrl(JfServerAddress(scheme, host, port, subp, false).value)
    end function
    check("base url, default https port left out", JfSame(base("https", "media.example.com", 443, ""), "https://media.example.com"))
    check("base url, default http port left out", JfSame(base("http", "nas", 80, ""), "http://nas"))
    check("base url keeps a non-default port", JfSame(base("http", "nas", 8096, ""), "http://nas:8096"))
    check("base url keeps 80 on https", JfSame(base("https", "nas", 80, ""), "https://nas:80"))
    check("base url keeps the subpath", JfSame(base("https", "media.example.com", 8920, "/jf/x"), "https://media.example.com:8920/jf/x"))
    check("base url brackets an IPv6 literal", JfSame(base("http", "fd00::1", 8096, ""), "http://[fd00::1]:8096"))

    ' ---- Cleartext (ADR-0014) ----
    needs = function(scheme as string, host as string, via as boolean) as boolean
        return JfCleartextNeedsConfirmation(JfServerAddress(scheme, host, 8096, "", via).value)
    end function
    check("https never asks", not needs("https", "media.example.com", false))
    check("https on a private host never asks", not needs("https", "192.168.1.10", false))
    check("http to a private IP typed by the user does not ask", not needs("http", "192.168.1.10", false))
    check("http to a loopback address does not ask", not needs("http", "127.0.0.1", false))
    check("http to a bare name does not ask (accepted risk)", not needs("http", "jellyfin", false))
    check("http to a .local name does not ask (accepted risk)", not needs("http", "nas.local", false))
    check("http to a .home.arpa name does not ask", not needs("http", "nas.home.arpa", false))
    check("http to a public name asks", needs("http", "media.example.com", false))
    check("http to a public IP asks", needs("http", "8.8.8.8", false))
    check("http to carrier-grade NAT asks", needs("http", "100.64.0.1", false))
    check("http to an absolute single label asks", needs("http", "ai.", false))
    check("http reached by fallback asks even on a private host", needs("http", "192.168.1.10", true))
    check("https reached... (viaFallback is only an http notion)", not needs("https", "192.168.1.10", true))
    check("http to a private IP is cleartext", JfIsCleartext(JfServerAddress("http", "192.168.1.10", 8096, "", false).value))
    check("http to a public name is cleartext", JfIsCleartext(JfServerAddress("http", "media.example.com", 8096, "", false).value))
    check("https is not cleartext", not JfIsCleartext(JfServerAddress("https", "media.example.com", 443, "", false).value))
    check("http to a mapped public IPv6 asks", needs("http", "::ffff:8.8.8.8", false))
    check("http to a unique-local IPv6 does not ask", not needs("http", "fd00::1", false))

    ' ---- Equality and binding ----
    mk = function(scheme as string, host as string, port as integer, subp as string) as object
        return JfServerAddress(scheme, host, port, subp, false).value
    end function
    check("the same address is equal", JfAddressesEqual(mk("http", "nas", 8096, ""), mk("http", "nas", 8096, "")))
    check("another port is not equal", not JfAddressesEqual(mk("http", "nas", 8096, ""), mk("http", "nas", 8097, "")))
    check("another subpath is not equal", not JfAddressesEqual(mk("http", "nas", 8096, "/a"), mk("http", "nas", 8096, "/b")))
    check("another subpath case is not equal", not JfAddressesEqual(mk("http", "nas", 8096, "/a"), mk("http", "nas", 8096, "/A")))
    check("another scheme is not equal", not JfAddressesEqual(mk("http", "nas", 443, ""), mk("https", "nas", 443, "")))
    check("fallback is part of equality", not JfAddressesEqual(JfServerAddress("http", "nas", 80, "", true).value, mk("http", "nas", 80, "")))
    check("non-addresses are not equal", not JfAddressesEqual(invalid, invalid))
    check("binds to itself", JfBindsTo(mk("http", "nas", 8096, ""), mk("http", "nas", 8096, "")))
    check("an upgrade to https on 443 binds", JfBindsTo(mk("https", "nas", 443, ""), mk("http", "nas", 8096, "")))
    check("an upgrade to https on the same port binds", JfBindsTo(mk("https", "nas", 8096, ""), mk("http", "nas", 8096, "")))
    check("an upgrade to another port does not bind", not JfBindsTo(mk("https", "nas", 8920, ""), mk("http", "nas", 8096, "")))
    check("a downgrade never binds", not JfBindsTo(mk("http", "nas", 443, ""), mk("https", "nas", 443, "")))
    check("another host does not bind", not JfBindsTo(mk("http", "nas2", 8096, ""), mk("http", "nas", 8096, "")))
    check("another subpath does not bind", not JfBindsTo(mk("http", "nas", 8096, "/a"), mk("http", "nas", 8096, "")))

    ' ---- Totality over awkward text ----
    odd = ["http://", "://", "[", "]", "[]", "[:]", "::", "a:b:c", "http://[", "http://[]", "#", "?", "/", "//", "http:///", "a/b/c", "%", "%%", "http://a%2fb", "a#b", "a?b", "http://:80", "[::1", "::1]"]
    allSafe = true
    for each t in odd
        r = JfParseAddress(t)
        if (type(r.ok) <> "Boolean" and type(r.ok) <> "roBoolean")
            allSafe = false
        end if
    end for
    check("parsing odd text is total", allSafe)
    check("parsing is stable", JfParseAddress("https://a.example/x").value.subpath = JfParseAddress("https://a.example/x").value.subpath)

    ' The accepted spellings render back to themselves.
    for each t in ["https://media.example.com", "http://192.168.1.10:8096", "http://nas:8096/jf", "https://media.example.com:8920/a/b"]
        c = candidateOf(t)
        built = JfAddressAt(c, c.scheme)
        check("round trip " + t, built.ok and JfSame(JfAddressBaseUrl(built.value), t))
    end for

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
