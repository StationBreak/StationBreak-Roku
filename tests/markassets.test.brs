' Headless tests of source/platform/MarkAssets.bs: how the index is built from a file system. The test doubles below have ONLY the members the Roku's roFileSystem has on a device (GetDirectoryListing): a call to anything else
' (the ListDir that does not exist on a Streaming Stick, firmware 15.3.4, and took Main() down at launch) fails here the way it fails there. Synthetic names only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function listingOf(names as object) as object
    list = CreateObject("roList")
    for each name in names
        list.addTail(name)
    end for
    return list
end function

' A file system with GetDirectoryListing only; it records the paths it was asked for.
function fsWith(names as object) as object
    fs = { asked: [], names: names }
    fs.GetDirectoryListing = function(path as string) as object
        m.asked.push(path)
        return listingOf(m.names)
    end function
    return fs
end function

sub Main()
    m.total = 0
    m.failed = 0
    good = ["sl_002_little-farm_64dp.png", "sl_004_sing-along-station_64dp.png", "sl_004_sing-along-station_48dp.png", "readme.md"]

    fs = fsWith(good)
    index = MarkAssetIndexFrom(fs)
    check("the index is built through GetDirectoryListing, once, on the folder without its trailing slash", fs.asked.count() = 1 and fs.asked[0] = "pkg:/images/channelmarks" and MarkAssetsDir() = "pkg:/images/channelmarks" and MarkAssetsFolder() = "pkg:/images/channelmarks/")
    check("the index holds the colour 64 dp marks by key", index.count() = 2 and index["little-farm"] = "sl_002_little-farm_64dp.png" and index["sing-along-station"] = "sl_004_sing-along-station_64dp.png")

    ' the method that does not exist on the device: a file system that only has ListDir gives an empty index and no error
    old = { names: good }
    old.ListDir = function(path as string) as object
        return listingOf(m.names)
    end function
    check("a file system with only ListDir (the method the device does not have) gives an empty index, not an error", MarkAssetIndexFrom(old).count() = 0)
    check("a file system with no members at all gives an empty index", MarkAssetIndexFrom({}).count() = 0)

    ' a listing that fails, or is not a list
    broken = {}
    broken.GetDirectoryListing = function(path as string) as object
        return invalid
    end function
    check("a listing that is invalid gives an empty index", MarkAssetIndexFrom(broken).count() = 0)
    text = {}
    text.GetDirectoryListing = function(path as string) as object
        return "not a list"
    end function
    check("a listing that is not a list gives an empty index", MarkAssetIndexFrom(text).count() = 0)
    raising = {}
    raising.GetDirectoryListing = function(path as string) as object
        x = invalid.nothing
        return invalid
    end function
    check("a listing that raises gives an empty index", MarkAssetIndexFrom(raising).count() = 0)
    check("names that are not text are skipped", MarkAssetIndexFrom(fsWith([5, invalid, "sl_002_little-farm_64dp.png"])).count() = 1)

    ' the real component, or none (the headless interpreter may not have one): never an error either way
    realOrNone = MarkAssetBuildIndex()
    check("the real roFileSystem (or its absence) gives an index and no error", type(realOrNone) = "roAssociativeArray")

    ' Main()'s warm-up on a global node double: nothing is added for an empty index, and a missing listing does not stop it
    added = { fields: invalid }
    node = { added: added }
    node.hasField = function(name as string) as boolean
        return false
    end function
    node.addFields = function(fields as object)
        m.added.fields = fields
    end function
    MarkAssetWarm(node)
    check("the warm-up never raises; it adds the index only when there is one", added.fields = invalid or type(added.fields.markIndex) = "roAssociativeArray")

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
