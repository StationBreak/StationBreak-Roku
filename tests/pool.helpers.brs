' Test-only helpers for the pool tests. The production builders (RuleSnapshot.bs) invent no defaults: an item with no runtime
' or creation time is left out. The tests that are about something else give their items the defaults of the reference's test
' builders here, where they cannot reach production. `check` is the calling test's.

' `o` as a new associative array with runtimeMs (30 minutes) and createdAtMs (0) filled in when absent.
function TestWithDefaults(o as object) as object
    out = {}
    for each key in o
        out[key] = o[key]
    end for
    if not out.doesExist("runtimeMs")
        out.runtimeMs = 1800000#
    end if
    if not out.doesExist("createdAtMs")
        out.createdAtMs = 0#
    end if
    return out
end function

' The snapshot of raw items (defaults filled), series and collections; the test fails if the builders refuse it.
function TestSnapshotOf(rawItems as object, rawSeries as object, rawCollections as object) as object
    filled = []
    for each o in rawItems
        filled.push(TestWithDefaults(o))
    end for
    result = PoolSnapshotOf(filled, rawSeries, rawCollections)
    if not result.ok
        check("the test snapshot builds", false)
        return PoolSnapshotOf([], [], []).value
    end if
    return result.value
end function

' One item built from `o` (defaults filled); the test fails if the builder refuses or leaves it out.
function TestItemOf(o as object) as object
    result = PoolItemOf(TestWithDefaults(o))
    good = result.ok and type(result.value) = "roAssociativeArray"
    if not good
        check("the test item builds", false)
        return {}
    end if
    return result.value
end function
