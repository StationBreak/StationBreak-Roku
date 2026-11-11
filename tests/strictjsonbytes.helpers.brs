' Helpers shared by the byte reader tests: text to UTF-8 bytes, and a parse that goes through the byte reader.

' The UTF-8 bytes of a string, one whole code point at a time (a surrogate pair is already one Asc on a Roku).
function Utf8BytesOf(text as string) as object
    out = CreateObject("roByteArray")
    ' The long inputs in the tests are ASCII, and mid() is O(i): take them in one call.
    if len(text) > 2000
        out.FromAsciiString(text)
        return out
    end if
    i = 0
    while i < len(text)
        i = i + 1
        c = asc(mid(text, i, 1))
        ' The brs interpreter reads UTF-16 units where a Roku reads whole code points: join a pair.
        if c >= 55296 and c <= 56319 and i < len(text)
            low = asc(mid(text, i + 1, 1))
            if low >= 56320 and low <= 57343
                c = 65536 + ((c - 55296) * 1024) + (low - 56320)
                i = i + 1
            end if
        end if
        if c < 128
            out.push(c)
        else if c < 2048
            out.push(192 + (c \ 64))
            out.push(128 + (c mod 64))
        else if c < 65536
            out.push(224 + (c \ 4096))
            out.push(128 + ((c \ 64) mod 64))
            out.push(128 + (c mod 64))
        else
            out.push(240 + (c \ 262144))
            out.push(128 + ((c \ 4096) mod 64))
            out.push(128 + ((c \ 64) mod 64))
            out.push(128 + (c mod 64))
        end if
    end while
    return out
end function

function ParseViaBytes(text as string) as object
    return StrictJsonParseBytes(Utf8BytesOf(text))
end function

' A byte array from a list of integers.
function BytesOf(values as object) as object
    out = CreateObject("roByteArray")
    for each v in values
        out.push(v)
    end for
    return out
end function
