' Headless test for the 64-bit primitives. scripts/test-runner.js runs this with the compiled U64.brs, Primitives.brs
' and the generated vectors file. Prints one FAIL line per failed check and a DONE line at the end.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok then
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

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

    ' Every vector in the generated file must have been checked (the count comes from the JSON, not from this loop).
    check("every vector was checked", m.total - before = VectorCheckCount())

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
