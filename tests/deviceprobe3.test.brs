' Device probe 3 (synthetic values only): is Double ARITHMETIC exact on a device, and what type does it have? JfFloor, GuideFloorDiv and GapFillFloor rest on it. The
' headless interpreter is exact; the device sweep (4c41b30) measured only Int()/Fix()/CInt() of a Double. Not part of the headless suite (device-sweep.js skips
' "deviceprobe*"); run on a Roku with: node --env-file=.env scripts/device-test.js deviceprobe3.test.brs core/GapFill. Each line: PROBE3 <label> type=<type> value=<text> exact=<yes|NO>.

sub probe3Show(label as string, value as dynamic, expected as double)
    t = type(value)
    shown = "?"
    exact = "?"
    if t = "Double" or t = "roDouble" or t = "Float" or t = "roFloat" or t = "LongInteger" or t = "roLongInteger" or t = "Integer" or t = "roInt" or t = "roInteger"
        shown = value.toStr()
        exact = "NO"
        if (0# + value) = expected
            exact = "yes"
        end if
    end if
    print "PROBE3 " + label + " type=" + t + " value=" + shown + " exact=" + exact
end sub

sub main()
    shift = 4503599627370496#
    probe3Show("(16777217# + 2^52) - 2^52 (must be 16777217)", (16777217# + shift) - shift, 16777217#)
    probe3Show("256# * 6890496# + 193# (must be 1763967169)", 256# * 6890496# + 193#, 1763967169#)
    probe3Show("(1760003723# * 1000#) + 457# (must be 1760003723457)", (1760003723# * 1000#) + 457#, 1760003723457#)
    probe3Show("1760003723457# + 1# (must be 1760003723458)", 1760003723457# + 1#, 1760003723458#)
    probe3Show("1760003723457# / 256# (must be 6875014544.753906...)", 1760003723457# / 256#, 6875014544.75390625#)
    probe3Show("GapFillFloor(16777217.5#) (must be 16777217)", GapFillFloor(16777217.5#), 16777217#)
    probe3Show("GapFillFloor(1760003723457.75#) (must be 1760003723457)", GapFillFloor(1760003723457.75#), 1760003723457#)
    bytes = GapFillMsToU64(1760003723457#)
    print "PROBE3 GapFillMsToU64(1760003723457) bytes=" + bytes[0].toStr() + "," + bytes[1].toStr() + "," + bytes[2].toStr() + "," + bytes[3].toStr() + "," + bytes[4].toStr() + "," + bytes[5].toStr() + "," + bytes[6].toStr() + "," + bytes[7].toStr() + " (must be 193,144,101,200,153,1,0,0)"
    ' The same value after one store in an associative array (the earlier probe saw a Double come back as roFloat from one).
    aa = { ms: (1760003723# * 1000#) + 457# }
    probe3Show("a Double product stored in an associative array (must stay exact)", aa.ms, 1760003723457#)
    print "DONE probe3"
end sub
