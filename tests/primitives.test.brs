' Headless test for the 64-bit primitives. scripts/test-runner.js runs this with the compiled U64.brs, Primitives.brs
' and the generated vectors file. Prints one FAIL line per failed check and a DONE line at the end.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok then
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function bytesToHex(bytes as object) as string
    hex = ""
    digits = "0123456789abcdef"
    for each b in bytes
        hex = hex + mid(digits, (b \ 16) + 1, 1) + mid(digits, (b mod 16) + 1, 1)
    end for
    return hex
end function

function bytesFromHex(hex as string) as object
    bytes = []
    i = 1
    while i < len(hex)
        bytes.push(val(mid(hex, i, 2), 16))
        i = i + 2
    end while
    return bytes
end function

sub main()
    m.total = 0
    m.failed = 0

    zero = U64FromHex("0000000000000000")
    ones = U64FromHex("ffffffffffffffff")
    one = U64FromHex("0000000000000001")

    ' Round trip and shape.
    check("hex round trip", U64ToHex(U64FromHex("0123456789abcdef")) = "0123456789abcdef")
    check("hex round trip all ones", U64ToHex(ones) = "ffffffffffffffff")

    ' Add wraps at 2^64 and carries across every limb.
    check("add wraps", U64ToHex(U64Add(ones, one)) = "0000000000000000")
    check("add carries", U64ToHex(U64Add(U64FromHex("00000000ffffffff"), one)) = "0000000100000000")
    check("add plain", U64ToHex(U64Add(U64FromHex("1111111111111111"), U64FromHex("2222222222222222"))) = "3333333333333333")

    ' Xor.
    check("xor", U64ToHex(U64Xor(U64FromHex("ff00ff00ff00ff00"), U64FromHex("0ff00ff00ff00ff0"))) = "f0f0f0f0f0f0f0f0")
    check("xor self", U64ToHex(U64Xor(ones, ones)) = "0000000000000000")

    ' Shift right is logical, across limb boundaries.
    check("shr 31", U64ToHex(U64ShiftRight(U64FromHex("8000000000000000"), 31)) = "0000000100000000")
    check("shr 30", U64ToHex(U64ShiftRight(ones, 30)) = "00000003ffffffff")
    check("shr 27", U64ToHex(U64ShiftRight(U64FromHex("0123456789abcdef"), 27)) = "000000002468acf1")
    check("shr 1", U64ToHex(U64ShiftRight(U64FromHex("8000000000000001"), 1)) = "4000000000000000")

    ' Multiply wraps modulo 2^64.
    check("mul by one", U64ToHex(U64Mul(U64FromHex("0123456789abcdef"), one)) = "0123456789abcdef")
    check("mul by zero", U64ToHex(U64Mul(ones, zero)) = "0000000000000000")
    check("mul wraps", U64ToHex(U64Mul(ones, ones)) = "0000000000000001")
    check("mul carry", U64ToHex(U64Mul(U64FromHex("00000000ffffffff"), U64FromHex("00000000ffffffff"))) = "fffffffe00000001")

    ' Unsigned compare.
    check("compare equal", U64Compare(ones, ones) = 0)
    check("compare high bit is larger", U64Compare(U64FromHex("8000000000000000"), U64FromHex("7fffffffffffffff")) = 1)
    check("compare lower", U64Compare(U64FromHex("0000000000000001"), U64FromHex("0000000000000002")) = -1)
    check("equals", U64Equals(U64FromHex("00000000000000ff"), U64FromHex("00000000000000ff")))

    ' Decimal edge cases.
    check("decimal max", U64ToHex(U64FromDecimal("18446744073709551615")) = "ffffffffffffffff")
    check("decimal overflow", U64FromDecimal("18446744073709551616") = invalid)
    check("decimal not digits", U64FromDecimal("12a") = invalid)
    check("decimal empty", U64FromDecimal("") = invalid)
    check("signed minus one", U64ToHex(U64FromSignedDecimal("-1")) = "ffffffffffffffff")
    check("signed min", U64ToHex(U64FromSignedDecimal("-9223372036854775808")) = "8000000000000000")
    check("signed max", U64ToHex(U64FromSignedDecimal("9223372036854775807")) = "7fffffffffffffff")
    check("signed over max", U64FromSignedDecimal("9223372036854775808") = invalid)
    check("signed under min", U64FromSignedDecimal("-9223372036854775809") = invalid)
    check("signed zero", U64ToHex(U64FromSignedDecimal("0")) = "0000000000000000")

    ' Seed strings are canonical: digits only, no leading zeros, at most 2^64 - 1.
    check("seed zero", U64ToDecimal(ParseSeed("0")) = "0")
    check("seed max", U64ToDecimal(ParseSeed("18446744073709551615")) = "18446744073709551615")
    check("seed leading zero", ParseSeed("007") = invalid)
    check("seed negative", ParseSeed("-1") = invalid)
    check("seed too big", ParseSeed("18446744073709551616") = invalid)
    check("seed empty", ParseSeed("") = invalid)
    check("seed plus sign", ParseSeed("+5") = invalid)

    ' UTF-8 bytes of a name.
    check("utf8 ascii", bytesToHex(Utf8Bytes("abc")) = "616263")
    check("utf8 two bytes", bytesToHex(Utf8Bytes(Chr(233))) = "c3a9")
    check("utf8 three bytes", bytesToHex(Utf8Bytes(Chr(31185))) = "e7a791")
    check("utf8 empty", bytesToHex(Utf8Bytes("")) = "")

    ' Floor division across the epoch boundary, on both sides of zero.
    e0 = EpochOf(-1#, 0, 0, 0, 1)
    check("epoch floor negative", e0.n = -1# and e0.epochStart = -3600000#)
    e1 = EpochOf(0#, 0, 0, 0, 24)
    check("epoch floor zero", e1.n = 0# and e1.epochStart = 0#)

    ' The FNV prime multiply agrees with the general multiply.
    prime = U64FromHex("00000100000001b3")
    samples = ["0000000000000000", "ffffffffffffffff", "cbf29ce484222325", "0123456789abcdef", "8000000000000001"]
    for each hex in samples
        h = U64FromHex(hex)
        check("fnv prime multiply " + hex, U64Equals(Fnv1a64MulPrime(h), U64Mul(h, prime)))
    end for

    ' Golden vectors.
    before = m.total
    vectors = SplitmixVectors()
    for i = 0 to vectors.count() - 1
        v = vectors[i]
        check("splitmix64 vector " + stri(i), U64ToHex(Splitmix64(U64FromHex(v.inputHex))) = v.outputHex)
    end for

    chain = SplitmixChain()
    state = U64FromHex(chain.startHex)
    for i = 0 to chain.outputs.count() - 1
        state = Splitmix64(state)
        check("splitmix64 chain " + stri(i), U64ToHex(state) = chain.outputs[i])
    end for

    fnv = Fnv1a64Vectors()
    for i = 0 to fnv.count() - 1
        v = fnv[i]
        check("fnv1a64 vector " + stri(i), U64ToHex(Fnv1a64(bytesFromHex(v.bytesHex))) = v.outputHex)
    end for


    ' Decimal conversion, both ways, for every splitmix64 vector value.
    decimals = SplitmixDecimals()
    for i = 0 to decimals.count() - 1
        v = decimals[i]
        check("decimal to hex (input) " + stri(i), U64ToHex(U64FromDecimal(v.inputDec)) = v.inputHex)
        check("hex to decimal (input) " + stri(i), U64ToDecimal(U64FromHex(v.inputHex)) = v.inputDec)
        check("decimal to hex (output) " + stri(i), U64ToHex(U64FromDecimal(v.outputDec)) = v.outputHex)
        check("hex to decimal (output) " + stri(i), U64ToDecimal(U64FromHex(v.outputHex)) = v.outputDec)
    end for

    ' Item IDs.
    ids = CanonicalIdVectors()
    for i = 0 to ids.count() - 1
        v = ids[i]
        check("normalise id " + stri(i), NormaliseId(v.input) = v.normalised)
        check("strict id " + stri(i), StrictId(v.input) = v.strict)
    end for

    ' Epoch maths.
    epochs = EpochMathVectors()
    for i = 0 to epochs.count() - 1
        v = epochs[i]
        e = EpochOf(v.t, v.offset, v.startHour, v.startMinute, v.epochHours)
        check("epoch n " + stri(i), e.n = v.n)
        check("epoch start " + stri(i), e.epochStart = v.epochStart)
    end for

    ' Epoch seeds, including n beyond 2^53 and negative n.
    epochSeeds = EpochSeedVectors()
    for i = 0 to epochSeeds.count() - 1
        v = epochSeeds[i]
        seed = U64FromHex(v.seedHex)
        check("epoch seed state " + stri(i), U64ToHex(EpochSeedState(seed, v.n)) = v.stateHex)
        check("epoch seed " + stri(i), U64ToHex(EpochSeed(seed, v.n)) = v.outputHex)
    end for

    ' Automatic-channel seeds.
    autos = AutoSeedVectors()
    for i = 0 to autos.count() - 1
        v = autos[i]
        bytes = AutoSeedBytes(v.serverId, v.kind, v.key)
        check("auto seed bytes " + stri(i), bytesToHex(bytes) = v.bytesHex)
        check("auto seed fnv " + stri(i), U64ToHex(Fnv1a64(bytes)) = v.fnvHex)
        check("auto seed " + stri(i), U64ToHex(AutoSeed(v.serverId, v.kind, v.key)) = v.seedHex)
    end for

    badAutos = AutoSeedInvalid()
    for i = 0 to badAutos.count() - 1
        v = badAutos[i]
        check("auto seed invalid: " + v.why, AutoSeed(v.serverId, v.kind, v.key) = invalid)
    end for

    ' Every vector in the generated file must have been checked (the count comes from the JSON, not from this loop).
    check("every vector was checked", m.total - before = VectorCheckCount())

    ' A genre name with an unpaired surrogate is refused, not silently re-encoded (the reference's AutoSeedVectorsTest: "Bad\uD800" and "\uDC00Bad").
    hi = chr(55296)
    lo = chr(56320)
    sid = string(32, "1")
    check("genre with a trailing lone high surrogate is invalid", AutoSeedBytes(sid, "genre", "Bad" + hi) = invalid and AutoSeed(sid, "genre", "Bad" + hi) = invalid)
    check("genre with a leading lone low surrogate is invalid", AutoSeedBytes(sid, "genre", lo + "Bad") = invalid)
    check("genre with a reversed pair is invalid", AutoSeedBytes(sid, "genre", lo + hi) = invalid)
    check("genre with a lone high surrogate before text is invalid", AutoSeedBytes(sid, "genre", hi + "Bad") = invalid)
    check("genre with a valid surrogate pair is kept", AutoSeedBytes(sid, "genre", "Ok" + hi + lo) <> invalid)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
