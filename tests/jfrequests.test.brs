' Headless test for src/source/jellyfin/JfRequests.bs and the request side of JfDevice.bs: the shape of every request description, where
' its secret travels, the URL and headers built from it, the PlaybackInfo body, and the stream URLs. Ported from the Vega
' mediaCalls, playbackCalls, quickConnect and hlsUrls tests and from the reference's request-shape tests. All ids, names and
' secrets are made up.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function lib() as string
    return "0123456789abcdef0123456789abcdef"
end function

function user() as string
    return "fedcba9876543210fedcba9876543210"
end function

function item() as string
    return "aaaaaaaabbbbbbbbccccccccdddddddd"
end function

function address() as object
    return JfServerAddress("https", "media.example.com", 8920, "/jf", false).value
end function

function identity() as object
    return { clientName: "StationBreak", deviceName: "Roku", appVersion: "0.1.0" }
end function

' The value of query parameter `name` of a description, or invalid; and how many times it appears.
function queryValue(r as object, name as string) as dynamic
    for each pair in r.query
        if JfSame(pair[0], name)
            return pair[1]
        end if
    end for
    return invalid
end function

function queryCount(r as object, name as string) as integer
    n = 0
    for each pair in r.query
        if JfSame(pair[0], name)
            n = n + 1
        end if
    end for
    return n
end function

' The pairs as "a=b&c=d", for exact comparisons.
function queryText(r as object) as string
    parts = []
    for each pair in r.query
        parts.push(pair[0] + "=" + pair[1])
    end for
    return parts.join("&")
end function

sub shape(name as string, r as object, method as string, path as string, secret as string)
    good = r.ok and JfSame(r.value.method, method) and JfSame(r.value.path, path) and JfSame(r.value.carriesSecret, secret)
    check(name + ": shape", good)
    if r.ok
        d = r.value
        check(name + ": token-bearing only for the header", d.tokenBearing = (secret = "authHeader"))
        check(name + ": no Authorization in the static headers", not d.headers.doesExist("Authorization"))
        check(name + ": asks for JSON", JfSame(d.headers["Accept"], "application/json"))
        check(name + ": a POST has a content type, other calls none", d.headers.doesExist("Content-Type") = (method = "POST"))
        check(name + ": a body only on a POST", (method = "POST") or d.body = invalid)
        check(name + ": a read cap", d.maxBodyBytes > 0 and d.maxBodyBytes <= JfMaxBodyBytes())
    end if
end sub

sub main()
    m.total = 0
    m.failed = 0
    q = chr(34)

    ' ---- Public probe ----
    r = JfReqPublicInfo()
    shape("probe", r, "GET", "System/Info/Public", "none")
    check("the probe sends no credentials or identity of any kind", r.value.identityHeader = false)
    check("the probe reads at most 64 KiB", r.value.maxBodyBytes = 65536)
    check("the probe has no query", r.value.query.count() = 0)
    check("the probe URL keeps the subpath", JfSame(JfRequestUrl(address(), r.value), "https://media.example.com:8920/jf/System/Info/Public"))
    h = JfRequestHeaders(r.value, identity(), "dev-1", "TOKEN-123")
    check("the probe headers carry no Authorization even when given a token", not h.doesExist("Authorization"))

    ' ---- Password sign-in ----
    r = JfReqPasswordSignIn("alice", "pa" + q + "ss\w" + chr(10) + "rd")
    shape("password sign-in", r, "POST", "Users/AuthenticateByName", "body")
    check("password sign-in is held to the strict rule", JfSame(r.value.signIn, "password"))
    check("the password body", JfSame(r.value.body, "{" + q + "Username" + q + ":" + q + "alice" + q + "," + q + "Pw" + q + ":" + q + "pa\" + q + "ss\\w\u000ard" + q + "}"))
    check("the body parses back to the same password", ParseJson(r.value.body).Pw = "pa" + q + "ss\w" + chr(10) + "rd")
    check("no secret in the query or the path", r.value.query.count() = 0 and instr(1, r.value.path, "ss") = 0)
    h = JfRequestHeaders(r.value, identity(), "dev-1", invalid)
    check("sign-in sends the identity header without a token", type(h) = "roAssociativeArray" and instr(1, h["Authorization"], "Token=") = 0 and instr(1, h["Authorization"], "DeviceId=" + q + "dev-1" + q) > 0)
    h = JfRequestHeaders(r.value, identity(), "dev-1", "SHOULD-NOT-APPEAR")
    check("a token is not added to a sign-in", instr(1, h["Authorization"], "SHOULD-NOT-APPEAR") = 0)
    check("an empty password is allowed (a user may have none)", JfReqPasswordSignIn("alice", "").ok)
    check("a user name that is not text is refused", not JfReqPasswordSignIn(5, "x").ok)
    check("a password that is not text is refused", not JfReqPasswordSignIn("a", invalid).ok)
    check("a 1025-character password is refused", not JfReqPasswordSignIn("a", string(1025, "x")).ok)
    check("a 1024-character password is sent", JfReqPasswordSignIn("a", string(1024, "x")).ok)
    r = JfReqPasswordSignIn("a" + chr(1), "p")
    check("a control character in a user name is escaped", instr(1, r.value.body, "\u0001") > 0)
    r = JfReqPasswordSignIn("alice", "SECRET-PW-1")
    bad = JfReqPasswordSignIn(5, "SECRET-PW-1")
    check("a refusal never holds the password", instr(1, FormatJson(bad), "SECRET") = 0 and not bad.ok)

    ' ---- Quick Connect ----
    shape("quick connect enabled", JfReqQuickConnectEnabled(), "GET", "QuickConnect/Enabled", "none")
    shape("quick connect initiate", JfReqQuickConnectInitiate(), "POST", "QuickConnect/Initiate", "none")
    check("initiate sends an empty body", JfReqQuickConnectInitiate().value.body = "")
    r = JfReqQuickConnectPoll("qc-secret-1")
    shape("quick connect poll", r, "GET", "QuickConnect/Connect", "query")
    check("the poll's secret is in the query, once", queryCount(r.value, "secret") = 1 and JfSame(queryValue(r.value, "secret"), "qc-secret-1"))
    check("the poll URL encodes the secret", JfSame(JfRequestUrl(address(), JfReqQuickConnectPoll("a b&c=d").value), "https://media.example.com:8920/jf/QuickConnect/Connect?secret=a%20b%26c%3Dd"))
    check("the poll's headers carry no token", instr(1, JfRequestHeaders(r.value, identity(), "d", "TOK")["Authorization"], "Token=") = 0)
    check("an empty poll secret is refused", not JfReqQuickConnectPoll("").ok)
    check("a poll secret that is not text is refused", not JfReqQuickConnectPoll(5).ok)
    check("an over-long poll secret is refused", not JfReqQuickConnectPoll(string(1025, "a")).ok)
    r = JfReqQuickConnectAuth("qc-secret-1")
    shape("quick connect sign-in", r, "POST", "Users/AuthenticateWithQuickConnect", "body")
    check("quick connect sign-in is its own kind", JfSame(r.value.signIn, "quickConnect"))
    check("the quick connect body", JfSame(r.value.body, "{" + q + "Secret" + q + ":" + q + "qc-secret-1" + q + "}"))
    check("the secret is not in the query", r.value.query.count() = 0)
    check("an empty quick connect secret is refused", not JfReqQuickConnectAuth("").ok)
    check("a quick connect secret that is not text is refused", not JfReqQuickConnectAuth(invalid).ok)

    ' ---- Session calls ----
    r = JfReqUsersMe()
    shape("users me", r, "GET", "Users/Me", "authHeader")
    h = JfRequestHeaders(r.value, identity(), "dev-1", "TOK-1")
    check("a token call carries the token in the header", instr(1, h["Authorization"], ", Token=" + q + "TOK-1" + q) > 0)
    check("a token call without a token has no headers", type(JfRequestHeaders(r.value, identity(), "dev-1", invalid)) = "Invalid")
    check("a token call with an empty token has no headers", type(JfRequestHeaders(r.value, identity(), "dev-1", "")) = "Invalid")
    check("an identity that cannot be encoded gives no headers", JfRequestHeaders(r.value, 5, "dev-1", "TOK") = invalid)
    check("the request itself is not changed by building headers", r.value.headers.count() = 2)
    shape("logout", JfReqLogout(), "POST", "Sessions/Logout", "authHeader")

    ' ---- Libraries ----
    r = JfReqLibraries()
    shape("libraries", r, "GET", "UserViews", "authHeader")
    check("a hidden library is still listed", JfSame(queryText(r.value), "includeHidden=true"))

    ' ---- Item pages ----
    r = JfReqLibraryItems("{" + UCase(lib()) + "}", 0, 200)
    shape("items", r, "GET", "Items", "authHeader")
    check("the library id is sent canonical", JfSame(queryValue(r.value, "parentId"), lib()))
    check("recursive", JfSame(queryValue(r.value, "recursive"), "true"))
    check("only movies and episodes", JfSame(queryValue(r.value, "includeItemTypes"), "Movie,Episode"))
    check("box sets are not collapsed away", JfSame(queryValue(r.value, "collapseBoxSetItems"), "false"))
    check("a stable order", JfSame(queryValue(r.value, "sortBy"), "SortName") and JfSame(queryValue(r.value, "sortOrder"), "Ascending"))
    check("the window", JfSame(queryValue(r.value, "startIndex"), "0") and JfSame(queryValue(r.value, "limit"), "200"))
    check("the total is asked for on the first page", JfSame(queryValue(r.value, "enableTotalRecordCount"), "true"))
    check("exactly the fields the snapshot needs", JfSame(queryValue(r.value, "fields"), "DateCreated,PremiereDate,Genres,Tags,Studios"))
    check("images and user data are not asked for", JfSame(queryValue(r.value, "enableImages"), "false") and JfSame(queryValue(r.value, "enableUserData"), "false"))
    check("no user id on the listing", queryValue(r.value, "userId") = invalid)
    check("every parameter once", queryCount(r.value, "limit") = 1 and queryCount(r.value, "startIndex") = 1 and queryCount(r.value, "fields") = 1)
    r2 = JfReqLibraryItems(lib(), 400, 50)
    check("the total is not asked for after the first page", JfSame(queryValue(r2.value, "enableTotalRecordCount"), "false") and JfSame(queryValue(r2.value, "startIndex"), "400") and JfSame(queryValue(r2.value, "limit"), "50"))
    check("a limit of 1 is allowed", JfReqLibraryItems(lib(), 0, 1).ok)
    check("a limit of 0 is refused", not JfReqLibraryItems(lib(), 0, 0).ok)
    check("a limit of 201 is refused", not JfReqLibraryItems(lib(), 0, 201).ok)
    check("a negative start is refused", not JfReqLibraryItems(lib(), -1, 10).ok)
    check("a start that is not a number is refused", not JfReqLibraryItems(lib(), "0", 10).ok)
    check("a limit that is not a number is refused", not JfReqLibraryItems(lib(), 0, "10").ok)
    check("a library id that is not an id is refused", not JfReqLibraryItems("not-an-id", 0, 10).ok)
    check("a library id with a path in it is refused", not JfReqLibraryItems("../" + lib(), 0, 10).ok)
    check("a library id that is not text is refused", not JfReqLibraryItems(5, 0, 10).ok)
    check("an empty library id is refused", not JfReqLibraryItems("", 0, 10).ok)
    url = JfRequestUrl(address(), r.value)
    check("the items URL", instr(1, url, "https://media.example.com:8920/jf/Items?parentId=" + lib() + "&recursive=true&includeItemTypes=Movie%2CEpisode&") = 1)
    check("the fields in the URL are encoded", instr(1, url, "fields=DateCreated%2CPremiereDate%2CGenres%2CTags%2CStudios") > 0)

    ' ---- Series, collections ----
    r = JfReqLibrarySeries(lib(), 0, 200)
    shape("series", r, "GET", "Items", "authHeader")
    check("only series", JfSame(queryValue(r.value, "includeItemTypes"), "Series"))
    check("the series fields", JfSame(queryValue(r.value, "fields"), "Genres,Tags,Studios,ProviderIds"))
    check("a series page is recursive under the library", JfSame(queryValue(r.value, "parentId"), lib()) and JfSame(queryValue(r.value, "recursive"), "true"))
    check("a series page is bounded like an item page", not JfReqLibrarySeries(lib(), 0, 201).ok and not JfReqLibrarySeries("x", 0, 10).ok)
    r = JfReqSeriesById(user(), item())
    shape("series by id", r, "GET", "Items/" + item(), "authHeader")
    check("a series by id is read as the user", JfSame(queryValue(r.value, "userId"), user()) and JfSame(queryValue(r.value, "fields"), "Genres,Tags,Studios,ProviderIds"))
    check("a series id with a path is refused", not JfReqSeriesById(user(), item() + "/../x").ok and not JfReqSeriesById("u", item()).ok)
    r = JfReqItemDetails(user(), item())
    shape("item details", r, "GET", "Items/" + item(), "authHeader")
    check("item details are read as the user, with only the overview and genres asked for", JfSame(queryValue(r.value, "userId"), user()) and JfSame(queryValue(r.value, "fields"), "Overview,Genres"))
    check("item details carry nothing but the user and the fields in the query", r.value.query.count() = 2)
    check("an item id with a path, or a user that is not an id, is refused", not JfReqItemDetails(user(), item() + "/../x").ok and not JfReqItemDetails("u", item()).ok and not JfReqItemDetails(user(), invalid).ok)
    r = JfReqCollections(0, 100)
    shape("collections", r, "GET", "Items", "authHeader")
    check("collections are box sets with no parent", JfSame(queryValue(r.value, "includeItemTypes"), "BoxSet") and queryValue(r.value, "parentId") = invalid and JfSame(queryValue(r.value, "recursive"), "true"))
    check("collections are not collapsed", JfSame(queryValue(r.value, "collapseBoxSetItems"), "false"))
    check("collections ask for no extras", JfSame(queryValue(r.value, "enableImages"), "false") and JfSame(queryValue(r.value, "enableUserData"), "false") and queryValue(r.value, "fields") = invalid)
    check("a collections page is bounded", not JfReqCollections(-1, 10).ok and not JfReqCollections(0, 0).ok)
    r = JfReqCollectionMembers(lib(), 200, 50)
    shape("collection members", r, "GET", "Items", "authHeader")
    check("members are direct (no recursion)", JfSame(queryValue(r.value, "parentId"), lib()) and queryValue(r.value, "recursive") = invalid)
    check("members: the window", JfSame(queryValue(r.value, "startIndex"), "200") and JfSame(queryValue(r.value, "enableTotalRecordCount"), "false"))
    check("a member page with a bad id is refused", not JfReqCollectionMembers("x", 0, 10).ok)

    ' ---- Incremental sync: ID-only listings and the changed-since filter ----
    r = JfReqLibraryItemIds(lib(), 200, 50)
    shape("item ids", r, "GET", "Items", "authHeader")
    check("item ids: the same items as the item pages, with no fields", JfSame(queryValue(r.value, "includeItemTypes"), "Movie,Episode") and JfSame(queryValue(r.value, "parentId"), lib()) and JfSame(queryValue(r.value, "recursive"), "true") and queryValue(r.value, "fields") = invalid and queryValue(r.value, "minDateLastSaved") = invalid)
    check("item ids: no images or user data, and the window", JfSame(queryValue(r.value, "enableImages"), "false") and JfSame(queryValue(r.value, "enableUserData"), "false") and JfSame(queryValue(r.value, "startIndex"), "200") and JfSame(queryValue(r.value, "limit"), "50"))
    r = JfReqLibrarySeriesIds(lib(), 0, 200)
    check("series ids are only series", r.ok and JfSame(queryValue(r.value, "includeItemTypes"), "Series") and queryValue(r.value, "fields") = invalid)
    r = JfReqCollectionIds(0, 100)
    check("collection ids are box sets with no parent", r.ok and JfSame(queryValue(r.value, "includeItemTypes"), "BoxSet") and queryValue(r.value, "parentId") = invalid and JfSame(queryValue(r.value, "enableTotalRecordCount"), "true"))
    check("an id listing does not collapse box sets, or their members would read as deleted", JfSame(queryValue(JfReqLibraryItemIds(lib(), 0, 10).value, "collapseBoxSetItems"), "false") and JfSame(queryValue(JfReqLibrarySeriesIds(lib(), 0, 10).value, "collapseBoxSetItems"), "false") and JfSame(queryValue(r.value, "collapseBoxSetItems"), "false"))
    check("an id listing is bounded like any page", not JfReqLibraryItemIds(lib(), 0, 201).ok and not JfReqLibrarySeriesIds("x", 0, 10).ok and not JfReqCollectionIds(-1, 10).ok)
    ' The moment is an Integer of seconds, as roDateTime.AsSeconds() gives it.
    since% = 1798000000
    for each made in [JfReqLibraryItems(lib(), 0, 10, since%), JfReqLibrarySeries(lib(), 0, 10, since%), JfReqCollections(0, 10, since%)]
        check("changed since: the UTC moment", made.ok and JfSame(queryValue(made.value, "minDateLastSaved"), "2026-12-23T04:26:40Z") and queryCount(made.value, "minDateLastSaved") = 1)
    end for
    check("changed since is left out unless given", queryValue(JfReqLibraryItems(lib(), 0, 10).value, "minDateLastSaved") = invalid and queryValue(JfReqCollections(0, 10).value, "minDateLastSaved") = invalid)
    ' The headless interpreter short-circuits and/or, so this cannot show a guard that relies on it: JfPushChangedSince checks the type on its own line.
    check("changed since that is not a time is refused", not JfReqLibraryItems(lib(), 0, 10, -1).ok and not JfReqLibrarySeries(lib(), 0, 10, "2026").ok and not JfReqCollections(0, 10, 1.5).ok)

    ' ---- Playback info ----
    caps = JfDeviceCapabilities()
    pb = { startMs: 90000, audioIndex: invalid, subtitleIndex: invalid, forceTranscode: false }
    r = JfReqPlaybackInfo(item(), user(), pb, caps)
    shape("playback info", r, "POST", "Items/" + item() + "/PlaybackInfo", "authHeader")
    body = ParseJson(r.value.body)
    check("the body is JSON", type(body) = "roAssociativeArray")
    check("the user and the start", body.UserId = user() and body.StartTimeTicks = 900000000&)
    check("no track is named, so the user's preferences apply", not body.doesExist("AudioStreamIndex") and not body.doesExist("SubtitleStreamIndex"))
    check("direct play and stream are allowed", body.EnableDirectPlay = true and body.EnableDirectStream = true and body.EnableTranscoding = true and body.AllowVideoStreamCopy = true and body.AllowAudioStreamCopy = true)
    check("a live stream is not opened", body.AutoOpenLiveStream = false)
    check("the bitrate", body.MaxStreamingBitrate = 20000000 and body.DeviceProfile.MaxStreamingBitrate = 20000000)
    check("the body holds no token or secret", instr(1, r.value.body, "Token") = 0 and instr(1, r.value.body, "Secret") = 0 and instr(1, r.value.body, "Pw") = 0)
    p = body.DeviceProfile
    check("the profile's name", p.Name = "StationBreak")
    check("one direct play profile", p.DirectPlayProfiles.count() = 1 and p.DirectPlayProfiles[0].Container = "m4v,mov,mp4" and p.DirectPlayProfiles[0].Type = "Video" and p.DirectPlayProfiles[0].VideoCodec = "h264" and p.DirectPlayProfiles[0].AudioCodec = "aac")
    t = p.TranscodingProfiles[0]
    check("one HLS transcoding profile with TS segments", p.TranscodingProfiles.count() = 1 and t.Container = "ts" and t.Protocol = "hls" and t.VideoCodec = "h264" and t.AudioCodec = "aac" and t.Context = "Streaming" and t.MaxAudioChannels = "2" and t.BreakOnNonKeyFrames = true)
    check("no container profiles", p.ContainerProfiles.count() = 0)
    cp = p.CodecProfiles
    check("a video and an audio codec profile", cp.count() = 2 and cp[0].Type = "Video" and cp[0].Codec = "h264" and cp[1].Type = "VideoAudio" and cp[1].Codec = "aac")
    c = cp[0].Conditions
    check("the video conditions", c.count() = 5 and c[0].Property = "VideoProfile" and c[0].Condition = "EqualsAny" and c[0].Value = "baseline|constrained baseline|main|high" and c[1].Property = "VideoLevel" and c[1].Value = "41" and c[2].Property = "Width" and c[2].Value = "1920" and c[3].Property = "Height" and c[3].Value = "1080" and c[4].Property = "VideoBitDepth" and c[4].Value = "8")
    check("every condition is required", c[0].IsRequired = true and c[4].IsRequired = true)
    check("the audio condition", cp[1].Conditions[0].Property = "AudioChannels" and cp[1].Conditions[0].Condition = "LessThanEqual" and cp[1].Conditions[0].Value = "2")
    sp = p.SubtitleProfiles
    check("text subtitles are embedded, vtt is external, pictures are burned in", sp.count() = 7 + 1 + 8 and sp[0].Format = "srt" and sp[0].Method = "Embed" and sp[7].Format = "vtt" and sp[7].Method = "External" and sp[8].Format = "pgs" and sp[8].Method = "Encode")
    check("the order of the body's members", instr(1, r.value.body, q + "UserId" + q) = 2 and instr(1, r.value.body, q + "StartTimeTicks" + q) < instr(1, r.value.body, q + "DeviceProfile" + q))

    forced = JfReqPlaybackInfo(item(), user(), { startMs: 0, audioIndex: 2, subtitleIndex: 5, forceTranscode: true }, caps)
    fb = ParseJson(forced.value.body)
    check("a forced transcode turns direct play and stream copy off", fb.EnableDirectPlay = false and fb.EnableDirectStream = false and fb.AllowVideoStreamCopy = false and fb.AllowAudioStreamCopy = true and fb.EnableTranscoding = true)
    check("the chosen tracks are sent", fb.AudioStreamIndex = 2 and fb.SubtitleStreamIndex = 5 and fb.StartTimeTicks = 0)
    check("a negative start is the start", ParseJson(JfReqPlaybackInfo(item(), user(), { startMs: -5, forceTranscode: false }, caps).value.body).StartTimeTicks = 0)
    check("a half-millisecond start is under a tick count of one, so zero", ParseJson(JfReqPlaybackInfo(item(), user(), { startMs: 0.5, forceTranscode: false }, caps).value.body).StartTimeTicks = 0)
    check("ticks are exact", JfSame(JfTicksText(1), "10000") and JfSame(JfTicksText(123456789), "1234567890000") and JfSame(JfTicksText(3600000#), "36000000000") and JfSame(JfTicksText(86400000# * 400#), "345600000000000"))
    check("the largest start is capped at the largest tick count", JfSame(JfTicksText(922337203685477#), "9223372036854775807") and JfSame(JfTicksText(9000000000000000#), "9223372036854775807") and JfSame(JfTicksText(922337203685476#), "9223372036854760000"))
    check("a start that is not a number is refused", JfTicksText("5") = invalid and JfTicksText(invalid) = invalid)
    check("playback info with a bad item is refused", not JfReqPlaybackInfo("nope", user(), pb, caps).ok)
    check("playback info with a bad user is refused", not JfReqPlaybackInfo(item(), "nope", pb, caps).ok)
    check("playback info with a bad forceTranscode is refused", not JfReqPlaybackInfo(item(), user(), { startMs: 0, forceTranscode: "no" }, caps).ok)
    check("playback info with a bad track is refused", not JfReqPlaybackInfo(item(), user(), { startMs: 0, audioIndex: -1, forceTranscode: false }, caps).ok and not JfReqPlaybackInfo(item(), user(), { startMs: 0, subtitleIndex: "1", forceTranscode: false }, caps).ok)
    check("playback info with no request is refused", not JfReqPlaybackInfo(item(), user(), invalid, caps).ok)
    evil = JfDeviceCapabilities()
    evil.audioDecoders = ["aac,evil"]
    check("a codec name that adds a list entry is refused", not JfReqPlaybackInfo(item(), user(), pb, evil).ok)
    evil = JfDeviceCapabilities()
    evil.videoCodecs[0].profiles = ["high|main"]
    check("a profile name that adds an entry is refused", not JfReqPlaybackInfo(item(), user(), pb, evil).ok)
    evil = JfDeviceCapabilities()
    evil.maxStreamingBitrate = 100
    check("a bitrate under the audio reserve is refused", not JfReqPlaybackInfo(item(), user(), pb, evil).ok)
    check("capabilities that are not an object are refused", not JfReqPlaybackInfo(item(), user(), pb, "caps").ok)
    withPass = JfDeviceCapabilities()
    withPass.audioDecoders = ["aac", "ac3"]
    withPass.audioPassthrough = ["ac3", "eac3"]
    b2 = ParseJson(JfReqPlaybackInfo(item(), user(), pb, withPass).value.body)
    check("passthrough audio is direct played and offered in the transcode", b2.DeviceProfile.DirectPlayProfiles[0].AudioCodec = "aac,ac3,eac3" and b2.DeviceProfile.TranscodingProfiles[0].AudioCodec = "aac,ac3,eac3")
    check("only the decoded-not-passed-through audio is channel limited", b2.DeviceProfile.CodecProfiles[1].Codec = "aac")

    ' ---- Stop encoding ----
    r = JfReqStopEncoding("dev-1", "play-session-1")
    shape("stop encoding", r, "DELETE", "Videos/ActiveEncodings", "authHeader")
    check("the device and the session are in the query", JfSame(queryValue(r.value, "DeviceId"), "dev-1") and JfSame(queryValue(r.value, "PlaySessionId"), "play-session-1"))
    check("stop encoding refuses a bad session", not JfReqStopEncoding("dev-1", "a/b").ok and not JfReqStopEncoding("dev-1", invalid).ok and not JfReqStopEncoding("", "s").ok)

    ' ---- From a description to a URL ----
    r = JfReqLibraryItems(lib(), 0, 10)
    check("a path with a dot segment gives no URL", type(JfRequestUrl(address(), { path: "Items/../x", query: [] })) = "Invalid")
    check("an empty segment gives no URL", type(JfRequestUrl(address(), { path: "Items//x", query: [] })) = "Invalid")
    check("a leading slash gives no URL", type(JfRequestUrl(address(), { path: "/Items", query: [] })) = "Invalid")
    check("a percent sign in a path gives no URL", type(JfRequestUrl(address(), { path: "Items/%2e", query: [] })) = "Invalid")
    check("a space in a path gives no URL", type(JfRequestUrl(address(), { path: "It ems", query: [] })) = "Invalid")
    check("a query value that cannot be encoded gives no URL", type(JfRequestUrl(address(), { path: "Items", query: [["a", 5]] })) = "Invalid")
    check("no address gives no URL", JfRequestUrl(invalid, r.value) = invalid)
    check("a URL with no query has no question mark", JfSame(JfRequestUrl(JfServerAddress("http", "nas", 80, "", false).value, { path: "Users/Me", query: [] }), "http://nas/Users/Me"))
    check("the ids list is encoded and long ids lists are fine", len(JfRequestUrl(address(), { path: "Items", query: [["ids", string(1650, ",")]] })) > 4000)

    ' ---- HLS URLs ----
    source = { id: "src-1_a", defaultAudioIndex: 1 }
    u = JfHlsUrl(address(), item(), "play-1", source, invalid, invalid, caps, false)
    expected = "https://media.example.com:8920/jf/Videos/" + item() + "/master.m3u8?MediaSourceId=src-1_a&PlaySessionId=play-1&VideoCodec=h264&AudioCodec=aac&MaxAudioChannels=2&TranscodingMaxAudioChannels=2&MaxWidth=1920&MaxHeight=1080&h264-level=41&h264-profile=baseline%2Cconstrainedbaseline%2Cmain%2Chigh&h264-videobitdepth=8&MaxStreamingBitrate=20000000&VideoBitrate=19808000&AudioBitrate=192000&SegmentContainer=ts&BreakOnNonKeyFrames=True&AllowVideoStreamCopy=true&AllowAudioStreamCopy=true&AudioStreamIndex=1"
    check("the HLS URL", u.ok and JfSame(u.value, expected))
    check("the HLS URL has no credential", instr(1, u.value, "api_key") = 0 and instr(1, lcase(u.value), "token") = 0 and instr(1, lcase(u.value), "apikey") = 0 and instr(1, u.value, "@") = 0)
    check("the HLS URL has no start", instr(1, u.value, "StartTimeTicks") = 0)
    check("the HLS URL carries the device's limits and TS segments", instr(1, u.value, "SegmentContainer=ts") > 0 and instr(1, u.value, "VideoCodec=h264") > 0)
    u = JfHlsUrl(address(), item(), invalid, { id: "s", defaultAudioIndex: invalid }, invalid, invalid, caps, true)
    check("no play session and no audio track are left out", u.ok and instr(1, u.value, "PlaySessionId") = 0 and instr(1, u.value, "AudioStreamIndex") = 0)
    check("a forced transcode does not copy the video", instr(1, u.value, "AllowVideoStreamCopy=false") > 0 and instr(1, u.value, "AllowAudioStreamCopy=true") > 0)
    u = JfHlsUrl(address(), item(), "p", source, 3, invalid, caps, false)
    check("an asked-for audio track wins over the source's default", instr(1, u.value, "AudioStreamIndex=3") > 0 and instr(1, u.value, "AudioStreamIndex=1") = 0)
    u = JfHlsUrl(address(), item(), "p", source, invalid, 4, caps, false)
    check("a burned-in subtitle", instr(1, u.value, "SubtitleStreamIndex=4&SubtitleMethod=Encode") > 0)
    u = JfHlsUrl(address(), item(), "p", source, invalid, invalid, caps, false)
    check("no subtitle by default", instr(1, u.value, "Subtitle") = 0)
    check("a subtitle index of zero is a subtitle", instr(1, JfHlsUrl(address(), item(), "p", source, invalid, 0, caps, false).value, "SubtitleStreamIndex=0") > 0)
    check("an audio index of zero is an index", instr(1, JfHlsUrl(address(), item(), "p", source, 0, invalid, caps, false).value, "AudioStreamIndex=0") > 0)
    wide = JfDeviceCapabilities()
    wide.audioPassthrough = ["eac3", "ac3"]
    check("passthrough audio is in the URL, sorted", instr(1, JfHlsUrl(address(), item(), "p", source, invalid, invalid, wide, false).value, "AudioCodec=aac%2Cac3%2Ceac3") > 0)
    noLevel = JfDeviceCapabilities()
    noLevel.videoCodecs[0].maxLevel = invalid
    check("a codec with no level sends none", instr(1, JfHlsUrl(address(), item(), "p", source, invalid, invalid, noLevel, false).value, "h264-level") = 0)
    check("an address with no subpath", instr(1, JfHlsUrl(JfServerAddress("http", "nas", 8096, "", false).value, item(), "p", source, invalid, invalid, caps, false).value, "http://nas:8096/Videos/") = 1)
    for each bad in [".", "..", "a/b", "a b", "a%2fb", "", "a?b", "a#b", "a" + chr(10)]
        check("an item id of [" + bad + "] is refused", not JfHlsUrl(address(), bad, "p", source, invalid, invalid, caps, false).ok)
        check("a source id of [" + bad + "] is refused", not JfHlsUrl(address(), item(), "p", { id: bad, defaultAudioIndex: invalid }, invalid, invalid, caps, false).ok)
        check("a play session of [" + bad + "] is refused", not JfHlsUrl(address(), item(), bad, source, invalid, invalid, caps, false).ok)
    end for
    check("an audio index that is not a number is refused", not JfHlsUrl(address(), item(), "p", source, "1", invalid, caps, false).ok)
    check("a forceTranscode that is not a boolean is refused", not JfHlsUrl(address(), item(), "p", source, invalid, invalid, caps, "no").ok)
    check("a source that is not an object is refused", not JfHlsUrl(address(), item(), "p", "src", invalid, invalid, caps, false).ok)
    check("no address is refused", not JfHlsUrl(invalid, item(), "p", source, invalid, invalid, caps, false).ok)
    o = JfOriginalUrl(address(), item(), "p", "src-1")
    check("the original file URL", o.ok and JfSame(o.value, "https://media.example.com:8920/jf/Videos/" + item() + "/stream?static=true&mediaSourceId=src-1&playSessionId=p"))
    check("the original file URL without a session", JfSame(JfOriginalUrl(address(), item(), invalid, "s").value, "https://media.example.com:8920/jf/Videos/" + item() + "/stream?static=true&mediaSourceId=s"))
    check("the original URL refuses dot segments", not JfOriginalUrl(address(), "..", "p", "s").ok and not JfOriginalUrl(address(), item(), "p", ".").ok)

    ' ---- Subtitles ----
    srt = { index: 3, kind: "SUBTITLE", codec: "SubRip", delivery: "SEPARATE" }
    s = JfSubtitleUrl(address(), item(), "src-1", srt)
    check("a separate text subtitle is WebVTT", s.ok and JfSame(s.value, "https://media.example.com:8920/jf/Videos/" + item() + "/src-1/Subtitles/3/0/Stream.vtt"))
    check("the subtitle URL has no credential or query", instr(1, s.value, "?") = 0 and instr(1, lcase(s.value), "token") = 0)
    check("an embedded subtitle has no URL", type(JfSubtitleUrl(address(), item(), "s", { index: 3, kind: "SUBTITLE", codec: "srt", delivery: "IN_STREAM" }).value) = "Invalid")
    check("a picture subtitle has no URL", type(JfSubtitleUrl(address(), item(), "s", { index: 3, kind: "SUBTITLE", codec: "pgs", delivery: "SEPARATE" }).value) = "Invalid")
    check("a stream that is not a subtitle has no URL", type(JfSubtitleUrl(address(), item(), "s", { index: 3, kind: "AUDIO", codec: "srt", delivery: "SEPARATE" }).value) = "Invalid")
    check("a subtitle with no codec has no URL", type(JfSubtitleUrl(address(), item(), "s", { index: 3, kind: "SUBTITLE", codec: invalid, delivery: "SEPARATE" }).value) = "Invalid")
    check("a subtitle URL refuses a bad source id", not JfSubtitleUrl(address(), item(), "..", srt).ok)
    check("a subtitle URL refuses a bad index", not JfSubtitleUrl(address(), item(), "s", { index: -1, kind: "SUBTITLE", codec: "srt", delivery: "SEPARATE" }).ok)
    for each codec in ["srt", "subrip", "ass", "ssa", "vtt", "webvtt", "mov_text"]
        check("text codec " + codec, JfIsTextSubtitle(codec))
    end for
    for each codec in ["pgs", "dvdsub", "vobsub", "hdmv_pgs", "unknown", ""]
        check("not a text codec " + codec, not JfIsTextSubtitle(codec))
    end for

    ' ---- The device table ----
    d = JfDeviceCapabilities()
    check("the table is well formed", JfCapabilitiesOk(d))
    check("conservative values: H.264 only", d.videoCodecs.count() = 1 and d.videoCodecs[0].codec = "h264")
    check("conservative values: high profile, 1080p, 8 bit", d.videoCodecs[0].profiles.count() = 3 and d.videoCodecs[0].maxHeight = 1080 and d.videoCodecs[0].maxWidth = 1920 and d.videoCodecs[0].maxBitDepth = 8)
    check("conservative values: AAC stereo, no passthrough", d.audioDecoders.count() = 1 and d.audioPassthrough.count() = 0 and d.maxAudioChannels = 2)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
