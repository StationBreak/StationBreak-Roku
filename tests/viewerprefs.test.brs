' Headless tests of source/platform/ViewerPrefs.bs, over a stand-in for the registry section.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function fakeSection() as object
    s = { data: {}, flushes: 0, fail: false, flushFails: false }
    s.Exists = function(key as string) as boolean
        return m.data.doesExist(key)
    end function
    s.Read = function(key as string) as string
        if m.data.doesExist(key)
            return m.data[key]
        end if
        return ""
    end function
    s.Write = function(key as string, value as string) as boolean
        if m.fail
            return false
        end if
        m.data[key] = value
        return true
    end function
    s.Flush = function() as boolean
        m.flushes = m.flushes + 1
        return not m.flushFails
    end function
    s.Delete = function(key as string) as boolean
        return m.data.delete(key)
    end function
    return s
end function

sub main()
    m.total = 0
    m.failed = 0
    section = fakeSection()
    registry = { space: 10000 }
    registry.GetSpaceAvailable = function() as integer
        return m.space
    end function
    for each setting in [["theme", "Dark", "Light"], ["screenFit", "Safe", "Edge"], ["channelChange", "stan", "snow"], ["volumeLevelling", "true", "false"]]
        name = setting[0]
        check(name + ": the default with nothing stored", ViewerPrefRead(section, name) = setting[1])
        check(name + ": the other value is stored", ViewerPrefWrite(section, name, setting[2], registry) and ViewerPrefRead(section, name) = setting[2])
        check(name + ": back to the default", ViewerPrefWrite(section, name, setting[1], registry) and ViewerPrefRead(section, name) = setting[1])
        section.data[name] = "nonsense"
        check(name + ": an unknown stored value reads as the default", ViewerPrefRead(section, name) = setting[1])
    end for
    check("every write was flushed", section.flushes = 8)
    before = section.data.count()
    check("an unknown value is not written", not ViewerPrefWrite(section, "theme", "light", registry) and section.data.theme = "nonsense")
    check("an unknown name is not written", not ViewerPrefWrite(section, "other", "Dark", registry) and section.data.count() = before)
    check("an unknown name reads as empty", ViewerPrefRead(section, "other") = "")
    section.fail = true
    check("a refused write is false", not ViewerPrefWrite(section, "theme", "Light", registry))
    section.fail = false
    section.flushFails = true
    check("a refused flush puts the old value back", not ViewerPrefWrite(section, "theme", "Light", registry) and section.data.theme = "nonsense")
    section.data.delete("theme")
    check("a refused flush with nothing before leaves nothing", not ViewerPrefWrite(section, "theme", "Light", registry) and not section.Exists("theme"))
    section.flushFails = false
    registry.space = RegistryBudgetReserve()
    check("a write that would eat the session's reserve is refused", not ViewerPrefWrite(section, "theme", "Light", registry) and not section.Exists("theme"))
    check("so is one with no registry to measure", not ViewerPrefWrite(section, "theme", "Light", 7) and not section.Exists("theme"))
    print "DONE " + StrI(m.total).trim() + " checks, " + StrI(m.failed).trim() + " failed"
end sub
