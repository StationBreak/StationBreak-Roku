' Device probe 2 (synthetic values only): does a Double survive being stored in an associative array, an array, and a SceneGraph node
' field (the way the library and the lineup travel between Tasks)? Prints the type and the difference from the original. Not part of
' the headless suite; run on a Roku with scripts/device-test.js deviceprobe2.test.brs --all.

sub probe2Show(label as string, value as dynamic, original as double)
    t = type(value)
    diff = "?"
    if t = "Double" or t = "roDouble" or t = "Float" or t = "roFloat" or t = "LongInteger" or t = "roLongInteger" or t = "Integer" or t = "roInt" or t = "roInteger"
        diff = (0# + value - original).toStr()
    end if
    print "PROBE2 " + label + " type=" + t + " diff=" + diff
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

sub main()
    ms = 1700000000123#
    ticks = 54000000007#
    aa = {}
    aa.ms = ms
    aa.ticks = ticks
    probe2Show("aa assigned double ms", aa.ms, ms)
    probe2Show("aa assigned double ticks", aa.ticks, ticks)
    lit = { ms: 1700000000123# }
    probe2Show("aa literal double ms", lit.ms, ms)
    arr = [ms]
    probe2Show("array double ms", arr[0], ms)
    sum = aa.ms + 1#
    probe2Show("aa double plus 1", sum, ms + 1#)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.setMessagePort(port)
    node = CreateObject("roSGNode", "Node")
    if node = invalid
        print "PROBE2 node create failed"
    else
        node.addFields({ data: {} })
        node.data = { ms: ms, ticks: ticks, li: 3000000000&, i: 5, arr: [ms], inner: { ms: ms } }
        back = node.data
        probe2Show("node field double ms", back.ms, ms)
        probe2Show("node field double ticks", back.ticks, ticks)
        probe2Show("node field longinteger", back.li, 3000000000#)
        probe2Show("node field int", back.i, 5#)
        probe2Show("node field array double", back.arr[0], ms)
        probe2Show("node field nested double", back.inner.ms, ms)
    end if
    for each n in [1000, 10000, 32767, 32768, 65535, 65536, 100000, 1000000]
        print "INFO string-cap: n=" + n.toStr() + " String=" + len(String(n, " ")).toStr() + " repeatText=" + len(repeatText(n, " ")).toStr()
    end for
    print "DONE probe2"
end sub
