' Headless tests of source/app/DeepLink.bs: which launch args or input messages ask for a channel, and which channel. Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function boxedText(text as string) as object
    return box(text)
end function

sub main()
    m.total = 0
    m.failed = 0
    ' --- DeepLinkFrom
    link = DeepLinkFrom({ mediaType: "live", contentId: "chan-a" })
    check("a live link with an id is taken", link <> invalid and link.channelId = "chan-a")
    check("a boxed string id and type are taken", DeepLinkFrom({ mediaType: boxedText("live"), contentId: boxedText("chan-a") }) <> invalid)
    check("another media type is refused", DeepLinkFrom({ mediaType: "movie", contentId: "chan-a" }) = invalid)
    check("the media type is case-sensitive", DeepLinkFrom({ mediaType: "Live", contentId: "chan-a" }) = invalid)
    check("a missing media type is refused", DeepLinkFrom({ contentId: "chan-a" }) = invalid)
    check("a missing id is refused", DeepLinkFrom({ mediaType: "live" }) = invalid)
    check("an empty id is refused", DeepLinkFrom({ mediaType: "live", contentId: "" }) = invalid)
    check("a numeric id is refused", DeepLinkFrom({ mediaType: "live", contentId: 7 }) = invalid)
    check("an invalid id is refused", DeepLinkFrom({ mediaType: "live", contentId: invalid }) = invalid)
    check("a non-object is refused", DeepLinkFrom("live") = invalid and DeepLinkFrom(invalid) = invalid and DeepLinkFrom([1]) = invalid)
    check("a control character in the id is refused", DeepLinkFrom({ mediaType: "live", contentId: "a" + chr(10) + "b" }) = invalid)
    check("a NUL-range character is refused", DeepLinkFrom({ mediaType: "live", contentId: "a" + chr(1) }) = invalid)
    check("DEL is refused", DeepLinkFrom({ mediaType: "live", contentId: "a" + chr(127) }) = invalid)
    check("a space and punctuation in an id are not control characters", DeepLinkFrom({ mediaType: "live", contentId: "chan a/1:x" }) <> invalid)
    longest = string(DeepLinkMaxIdChars(), "x")
    check("an id of the longest length is taken", DeepLinkFrom({ mediaType: "live", contentId: longest }) <> invalid)
    check("an id one longer is refused", DeepLinkFrom({ mediaType: "live", contentId: longest + "x" }) = invalid)
    check("a numeric media type is refused", DeepLinkFrom({ mediaType: 7, contentId: "chan-a" }) = invalid)
    padded = DeepLinkFrom({ mediaType: "live", contentId: " chan-a " })
    check("a padded id is taken as it is, and so finds no channel", padded <> invalid and DeepLinkFind([{ id: "chan-a", number: 1 }], padded) = invalid)
    check("a non-ASCII id is taken (only ASCII control characters are refused)", DeepLinkFrom({ mediaType: "live", contentId: "ch" + chr(233) + "a" }) <> invalid)
    check("extra keys are ignored", DeepLinkFrom({ mediaType: "live", contentId: "chan-a", extra: "x" }) <> invalid)
    ' --- DeepLinkFind
    order = [{ id: "chan-a", number: 1 }, { id: "chan-b", number: 2 }, { id: "chan-c", number: 3 }]
    found = DeepLinkFind(order, { channelId: "chan-b" })
    check("a known id finds its channel", found <> invalid and found.number = 2)
    check("an unknown id finds nothing", DeepLinkFind(order, { channelId: "chan-z" }) = invalid)
    check("the match is exact, not a prefix", DeepLinkFind(order, { channelId: "chan" }) = invalid)
    check("the match is case-sensitive", DeepLinkFind(order, { channelId: "CHAN-A" }) = invalid)
    check("an empty order finds nothing", DeepLinkFind([], { channelId: "chan-a" }) = invalid)
    check("no order finds nothing", DeepLinkFind(invalid, { channelId: "chan-a" }) = invalid)
    check("no link finds nothing", DeepLinkFind(order, invalid) = invalid)
    check("a link without an id finds nothing", DeepLinkFind(order, {}) = invalid)
    check("a channel without an id is skipped", DeepLinkFind([{ number: 1 }, { id: "chan-b", number: 2 }], { channelId: "chan-b" }).number = 2)
    check("a non-object in the order is skipped", DeepLinkFind([7, { id: "chan-b", number: 2 }], { channelId: "chan-b" }).number = 2)
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
