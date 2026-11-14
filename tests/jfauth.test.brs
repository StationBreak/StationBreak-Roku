' Headless test for src/source/jellyfin/JfAuth.bs: the Authorization header value, where it may go (ADR-0016, decision 3), URL
' reading and the removal of api_key. Cases are ported from AuthHeaderTest.kt, MediaCallFactoryTest.kt and the Vega authHeader
' tests. The "token" below is a made-up string; no real value is used anywhere.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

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

function identity() as object
    return { clientName: "StationBreak", deviceName: "Living Room", appVersion: "0.1.0" }
end function

function addr(scheme as string, host as string, port as integer, subp as string, via as boolean) as object
    return JfServerAddress(scheme, host, port, subp, via).value
end function

' A session of a cleared kind: https, bound.
function cleared(address as object) as object
    return { address: address, acknowledgement: invalid, bound: true }
end function

function fields(header as string) as object
    return header.split(", ")
end function

sub main()
    m.total = 0
    m.failed = 0
    q = chr(34)

    ' ---- The header value ----
    h = JfAuthHeader(identity(), "device-1", invalid)
    expected = "MediaBrowser Client=" + q + "StationBreak" + q + ", Device=" + q + "Living%20Room" + q + ", DeviceId=" + q + "device-1" + q + ", Version=" + q + "0.1.0" + q
    check("header without a token", (type(h) = "String" or type(h) = "roString") and JfSame(h, expected))
    h = JfAuthHeader(identity(), "device-1", "tok-EN_1.x~")
    check("header with a token", (type(h) = "String" or type(h) = "roString") and JfSame(h, expected + ", Token=" + q + "tok-EN_1.x~" + q))
    check("header without a token has four fields", fields(JfAuthHeader(identity(), "d", invalid)).count() = 4)
    check("header with a token has five fields", fields(JfAuthHeader(identity(), "d", "t")).count() = 5)

    hostile = { clientName: "A" + q + ", Token=" + q + "x", deviceName: "B" + chr(13) + chr(10) + "Evil: 1", appVersion: "1,2" }
    h = JfAuthHeader(hostile, "id" + q, invalid)
    check("a device name cannot add a field, close quotes or break the line", (type(h) = "String" or type(h) = "roString") and fields(h).count() = 4 and instr(1, h, chr(13)) = 0 and instr(1, h, chr(10)) = 0)
    check("a quote and a comma are encoded", instr(1, h, "A%22%2C%20Token%3D%22x") > 0 and instr(1, h, "1%2C2") > 0)
    check("a control character is encoded", instr(1, h, "B%0D%0AEvil%3A%201") > 0)

    h = JfAuthHeader({ clientName: "caf" + chr(233), deviceName: chr(8364), appVersion: "v" }, "d", invalid)
    check("UTF-8 bytes are encoded", instr(1, h, "caf%C3%A9") > 0 and instr(1, h, "%E2%82%AC") > 0)
    emoji = chr(55357) + chr(56832)
    h = JfAuthHeader({ clientName: "a" + emoji, deviceName: "d", appVersion: "v" }, "d", invalid)
    check("a character outside the BMP is encoded as four bytes", instr(1, h, "a%F0%9F%98%80") > 0)
    h = JfAuthHeader({ clientName: "a" + chr(55357) + "b", deviceName: "d", appVersion: "v" }, "d", invalid)
    check("a lone surrogate is U+FFFD", instr(1, h, "a%EF%BF%BDb") > 0)
    long = repeatText(1024, "x")
    check("a 1024-character value is accepted", type(JfAuthHeader(identity(), long, "t")) = "String")
    check("a 1025-character device id gives no header", type(JfAuthHeader(identity(), long + "x", "t")) = "Invalid")
    check("a 1025-character token gives no header", type(JfAuthHeader(identity(), "d", long + "x")) = "Invalid")
    check("a 1025-character client name gives no header", JfAuthHeader({ clientName: long + "x", deviceName: "d", appVersion: "v" }, "d", invalid) = invalid)
    check("a value that is not text gives no header", JfAuthHeader({ clientName: 5, deviceName: "d", appVersion: "v" }, "d", invalid) = invalid)
    check("a token that is not text gives no header", type(JfAuthHeader(identity(), "d", 5)) = "Invalid")
    check("an identity that is not an object gives no header", JfAuthHeader("x", "d", invalid) = invalid)
    check("a device id that is not text gives no header", type(JfAuthHeader(identity(), invalid, invalid)) = "Invalid")
    check("every unreserved character is left alone", instr(1, JfAuthHeader(identity(), "AZaz09-._~", invalid), "DeviceId=" + q + "AZaz09-._~" + q) > 0)
    all = ""
    for c = 33 to 126
        all = all + chr(c)
    end for
    enc = JfEncodeComponent(all)
    check("every reserved ASCII character is encoded", (type(enc) = "String" or type(enc) = "roString") and not CreateObject("roRegex", "[^A-Za-z0-9._~%-]", "").isMatch(enc))
    check("a 64-piece boundary does not split a surrogate pair", JfSame(JfEncodeComponent(string(63, "a") + emoji + "b"), string(63, "a") + "%F0%9F%98%80b"))
    check("a long text with reserved characters is encoded", len(JfEncodeComponent(repeatText(3000, ","))) = 9000)
    check("an over-long component gives invalid", type(JfEncodeComponent(repeatText(8193, "a"))) = "Invalid")
    check("a component that is not text gives invalid", JfEncodeComponent(5) = invalid)
    check("an empty component is empty", JfSame(JfEncodeComponent(""), ""))

    ' ---- Where the header may go ----
    s = cleared(addr("https", "media.example.com", 443, "", false))
    check("same origin, plain GET, allowed", JfMayAttachAuth(s, "GET", "https://media.example.com/Videos/abc/master.m3u8?x=1"))
    check("HEAD is allowed", JfMayAttachAuth(s, "HEAD", "https://media.example.com/Videos/abc/stream"))
    check("the origin alone is allowed", JfMayAttachAuth(s, "GET", "https://media.example.com"))
    check("the origin with a slash is allowed", JfMayAttachAuth(s, "GET", "https://media.example.com/"))
    check("an explicit default port is the same origin", JfMayAttachAuth(s, "GET", "https://media.example.com:443/x"))
    check("scheme and host fold case", JfMayAttachAuth(s, "GET", "HTTPS://Media.Example.COM/x"))
    check("POST is refused", not JfMayAttachAuth(s, "POST", "https://media.example.com/x"))
    check("DELETE is refused", not JfMayAttachAuth(s, "DELETE", "https://media.example.com/x"))
    check("a lower-case method is not GET", not JfMayAttachAuth(s, "get", "https://media.example.com/x"))
    check("another host is refused", not JfMayAttachAuth(s, "GET", "https://other.example.com/x"))
    check("a host that merely contains ours is refused", not JfMayAttachAuth(s, "GET", "https://media.example.com.evil.example/x"))
    check("a sub-domain is refused", not JfMayAttachAuth(s, "GET", "https://cdn.media.example.com/x"))
    check("another port is refused", not JfMayAttachAuth(s, "GET", "https://media.example.com:8443/x"))
    check("http for an https session is refused", not JfMayAttachAuth(s, "GET", "http://media.example.com/x"))
    check("user-info is refused", not JfMayAttachAuth(s, "GET", "https://user@media.example.com/x"))
    check("user-info that looks like the host is refused", not JfMayAttachAuth(s, "GET", "https://media.example.com@evil.example/x"))
    check("a relative URL is refused", not JfMayAttachAuth(s, "GET", "/Videos/abc/master.m3u8"))
    check("a protocol-relative URL is refused", not JfMayAttachAuth(s, "GET", "//media.example.com/x"))
    check("a file URL is refused", not JfMayAttachAuth(s, "GET", "file://media.example.com/x"))
    check("a backslash is refused", not JfMayAttachAuth(s, "GET", "https://media.example.com\@evil.example/x"))
    check("non-ASCII text is refused", not JfMayAttachAuth(s, "GET", "https://media.example.com/caf" + chr(233)))
    check("an over-long URL is refused", not JfMayAttachAuth(s, "GET", "https://media.example.com/" + repeatText(4096, "a")))
    check("a URL that is not text is refused", not JfMayAttachAuth(s, "GET", invalid))
    check("a method that is not text is refused", not JfMayAttachAuth(s, invalid, "https://media.example.com/x"))
    check("an empty URL is refused", not JfMayAttachAuth(s, "GET", ""))
    check("a bad port is refused", not JfMayAttachAuth(s, "GET", "https://media.example.com:99999/x"))
    check("a space is refused", not JfMayAttachAuth(s, "GET", "https://media.example.com/a b"))

    ' The base path.
    p = cleared(addr("https", "media.example.com", 8920, "/jf", false))
    check("under the base path is allowed", JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/Videos/x"))
    check("the base path itself is allowed", JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf"))
    check("the base path with a slash is allowed", JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/"))
    check("a sibling path is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/other/x"))
    check("a path that only starts with the base is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf2/x"))
    check("the root is refused for a base path", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/"))
    check("the origin alone is refused for a base path", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920"))
    check("the base path is case-sensitive", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/JF/x"))
    check("an encoded slash is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/a%2Fb"))
    check("an encoded slash in lower case is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/a%2fb"))
    check("an encoded backslash is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/a%5Cb"))
    check("an encoded backslash in lower case is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/a%5cb"))
    check("a dot-dot segment out of the base is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/../x"))
    check("an encoded dot-dot segment is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/%2e%2E/x"))
    check("a single dot segment is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/./x"))
    check("a dot in a longer segment is fine", JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/a.b/..c"))
    check("a line feed in a dot segment counts as a dot segment", JfHasDotSegment("/a/.." + chr(10) + "/b"))
    check("a horizontal tab in a segment counts as a dot segment", JfHasDotSegment("/a/" + chr(9) + "/b"))
    check("a plain path holds no dot segment", not JfHasDotSegment("/a/b"))
    check("a space, DEL or raw non-ASCII character in a segment counts too", JfHasDotSegment("/a b") and JfHasDotSegment("/a" + chr(127)) and JfHasDotSegment("/caf" + chr(233)))
    check("a percent-encoded non-ASCII segment is no dot segment", not JfHasDotSegment("/jf/caf%C3%A9"))
    check("a path hidden in the query does not count", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/other?/jf/x"))
    check("a path hidden in the fragment does not count", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920/other#/jf/x"))
    check("an encoded slash in the query is not a path matter", JfMayAttachAuth(p, "GET", "https://media.example.com:8920/jf/x?a=b%2Fc"))
    check("a query on the origin of a base path is refused", not JfMayAttachAuth(p, "GET", "https://media.example.com:8920?/jf/x"))

    ' The session must be cleared.
    check("a session that is not bound is refused", not JfMayAttachAuth({ address: addr("https", "media.example.com", 443, "", false), acknowledgement: invalid, bound: false }, "GET", "https://media.example.com/x"))
    check("a session with no bound flag is refused", not JfMayAttachAuth({ address: addr("https", "media.example.com", 443, "", false) }, "GET", "https://media.example.com/x"))
    check("a bound flag that is not a boolean is refused", not JfMayAttachAuth({ address: addr("https", "media.example.com", 443, "", false), bound: "true" }, "GET", "https://media.example.com/x"))
    check("a session with no address is refused", not JfMayAttachAuth({ bound: true }, "GET", "https://media.example.com/x"))
    check("no session is refused", not JfMayAttachAuth(invalid, "GET", "https://media.example.com/x"))
    pub = addr("http", "media.example.com", 8096, "", false)
    check("cleartext to a public host with no acknowledgement is refused", not JfMayAttachAuth({ address: pub, acknowledgement: invalid, bound: true }, "GET", "http://media.example.com:8096/x"))
    check("cleartext to a public host with its acknowledgement is allowed", JfMayAttachAuth({ address: pub, acknowledgement: pub, bound: true }, "GET", "http://media.example.com:8096/x"))
    check("an acknowledgement for another port does not count", not JfMayAttachAuth({ address: pub, acknowledgement: addr("http", "media.example.com", 8097, "", false), bound: true }, "GET", "http://media.example.com:8096/x"))
    check("an acknowledgement for another subpath does not count", not JfMayAttachAuth({ address: pub, acknowledgement: addr("http", "media.example.com", 8096, "/a", false), bound: true }, "GET", "http://media.example.com:8096/x"))
    check("an acknowledgement that is not an address does not count", not JfMayAttachAuth({ address: pub, acknowledgement: "yes", bound: true }, "GET", "http://media.example.com:8096/x"))
    lan = addr("http", "192.168.1.10", 8096, "", false)
    check("cleartext to a private address typed by the user is allowed", JfMayAttachAuth({ address: lan, acknowledgement: invalid, bound: true }, "GET", "http://192.168.1.10:8096/x"))
    lanVia = addr("http", "192.168.1.10", 8096, "", true)
    check("cleartext by fallback needs an acknowledgement even on a private host", not JfMayAttachAuth({ address: lanVia, acknowledgement: invalid, bound: true }, "GET", "http://192.168.1.10:8096/x"))
    check("cleartext by fallback with its acknowledgement is allowed", JfMayAttachAuth({ address: lanVia, acknowledgement: lanVia, bound: true }, "GET", "http://192.168.1.10:8096/x"))
    check("an IPv6 session matches its bracketed URL", JfMayAttachAuth(cleared(addr("http", "fd00::1", 8096, "", false)), "GET", "http://[fd00::1]:8096/x"))
    check("https for an http session is refused", not JfMayAttachAuth({ address: lan, acknowledgement: invalid, bound: true }, "GET", "https://192.168.1.10:8096/x"))
    check("the gate: https never needs an acknowledgement", JfCleartextGate(addr("https", "media.example.com", 443, "", false), invalid))
    check("the gate: no address gives no", not JfCleartextGate(invalid, invalid))

    ' ---- Reading a URL ----
    u = JfParseUrl("HTTP://Nas.Example:8096/a/b?x=1&y=2#frag")
    check("a URL is read", type(u) = "roAssociativeArray" and u.scheme = "http" and JfSame(u.host, "nas.example") and u.port = 8096 and JfSame(u.path, "/a/b") and JfSame(u.query, "x=1&y=2"))
    u = JfParseUrl("https://nas.example")
    check("a URL with no path has an empty path and the default port", u.port = 443 and JfSame(u.path, "") and JfSame(u.query, ""))
    u = JfParseUrl("http://[fd00::1]/x")
    check("an IPv6 URL has no brackets in its host", JfSame(u.host, "fd00::1") and u.port = 80)
    check("a URL with a fragment but no query has no query", JfSame(JfParseUrl("https://nas.example/x#a?b").query, ""))

    ' ---- api_key ----
    check("api_key is removed", JfSame(JfStripApiKey("https://a.example/x?api_key=SECRET&b=1"), "https://a.example/x?b=1"))
    check("ApiKey is removed", JfSame(JfStripApiKey("https://a.example/x?b=1&ApiKey=SECRET"), "https://a.example/x?b=1"))
    check("API_KEY in any case is removed", JfSame(JfStripApiKey("https://a.example/x?API_KEY=S&c=2"), "https://a.example/x?c=2"))
    check("an encoded name is removed", JfSame(JfStripApiKey("https://a.example/x?api%5Fkey=S&c=2"), "https://a.example/x?c=2"))
    check("an encoded letter in the name is removed", JfSame(JfStripApiKey("https://a.example/x?%41piKey=S&c=2"), "https://a.example/x?c=2"))
    check("a repeated api_key is removed everywhere", JfSame(JfStripApiKey("https://a.example/x?api_key=1&b=2&api_key=3"), "https://a.example/x?b=2"))
    check("the query goes when nothing is left", JfSame(JfStripApiKey("https://a.example/x?api_key=S"), "https://a.example/x"))
    check("the fragment is kept", JfSame(JfStripApiKey("https://a.example/x?api_key=S#frag"), "https://a.example/x#frag"))
    check("an api_key with no value is removed", JfSame(JfStripApiKey("https://a.example/x?api_key&b=1"), "https://a.example/x?b=1"))
    check("another name that contains api_key is kept", JfSame(JfStripApiKey("https://a.example/x?my_api_key=1"), "https://a.example/x?my_api_key=1"))
    check("a URL with no query is untouched", JfSame(JfStripApiKey("https://a.example/api_key=1"), "https://a.example/api_key=1"))
    check("a value is not a name", JfSame(JfStripApiKey("https://a.example/x?b=api_key"), "https://a.example/x?b=api_key"))
    check("text that is not a URL is returned as it is", (type(JfStripApiKey(5)) = "Integer" or type(JfStripApiKey(5)) = "roInt" or type(JfStripApiKey(5)) = "roInteger"))

    check("a URL over the limit is refused, not scanned", type(JfStripApiKey("https://a.example/x?" + repeatText(JfMaxUrlChars(), "a") + "=1")) = "Invalid")
    check("a URL at the limit is still read", JfStripApiKey("https://a.example/x?api_key=1" + repeatText(JfMaxUrlChars() - 30, "z")) <> invalid)
    check("a percent sign that is not an escape does not stop the scan", JfSame(JfStripApiKey("https://a.example/x?a=%zz&api_key=S"), "https://a.example/x?a=%zz"))

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
