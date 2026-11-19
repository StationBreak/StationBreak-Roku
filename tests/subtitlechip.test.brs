' Headless tests of source/playback/LanguageCodes.bs and source/ui/SubtitleChip.bs (the Subtitles chip's text). Synthetic values only. The vectors for the
' folding are the reference's (LanguageCodes.kt): the same inputs and expected values; the display names are this port's own.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub main()
    m.total = 0
    m.failed = 0
    testCanonical()
    testSame()
    testName()
    testChip()
    print "DONE " + str(m.total).trim() + " checks, " + str(m.failed).trim() + " failed"
end sub

sub testCanonical()
    check("canonical eng", LanguageCanonical("eng") = "en")
    check("canonical en", LanguageCanonical("en") = "en")
    check("canonical ger", LanguageCanonical("ger") = "de")
    check("canonical deu", LanguageCanonical("deu") = "de")
    check("canonical fre", LanguageCanonical("fre") = "fr")
    check("canonical fra", LanguageCanonical("fra") = "fr")
    check("canonical upper case and spaces", LanguageCanonical("  ENG ") = "en")
    check("canonical region dash", LanguageCanonical("en-US") = "en")
    check("canonical region underscore", LanguageCanonical("pt_BR") = "pt")
    check("canonical unknown three letters stays", LanguageCanonical("xyz") = "xyz")
    check("canonical norwegian nb", LanguageCanonical("nb") = "no")
    check("canonical chinese", LanguageCanonical("chi") = "zh" and LanguageCanonical("zho") = "zh")
    check("canonical und is none", LanguageCanonical("und") = invalid)
    check("canonical zxx is none", LanguageCanonical("zxx") = invalid)
    check("canonical mul is none", LanguageCanonical("mul") = invalid)
    check("canonical empty is none", LanguageCanonical("") = invalid)
    check("canonical invalid is none", LanguageCanonical(invalid) = invalid)
    check("canonical a number is none", LanguageCanonical(5) = invalid)
end sub

sub testSame()
    check("same ger and deu", LanguageSame("ger", "deu"))
    check("same eng and en-GB", LanguageSame("eng", "en-GB"))
    check("not same eng and fra", not LanguageSame("eng", "fra"))
    check("not same when one is und", not LanguageSame("und", "und"))
    check("not same when one is missing", not LanguageSame(invalid, "eng"))
    check("same unknown codes equal", LanguageSame("xyz", "XYZ"))
end sub

sub testName()
    check("name eng", LanguageName("eng") = "English")
    check("name fra", LanguageName("fra") = "French")
    check("name deu", LanguageName("deu") = "German")
    check("name two-letter", LanguageName("ja") = "Japanese")
    check("name unknown code is Unknown", LanguageName("xyz") = "Unknown")
    check("name und is Unknown", LanguageName("und") = "Unknown")
    check("name invalid is Unknown", LanguageName(invalid) = "Unknown")
    names = {}
    allNamed = true
    for each row in LanguageTable()
        parts = row.split("|")
        if parts.count() <> 3 or LanguageName(parts[0]) <> parts[1]
            allNamed = false
        end if
        for each three in parts[2].split(" ")
            if LanguageName(three) <> parts[1]
                allNamed = false
            end if
        end for
    end for
    check("every table row names itself under every spelling", allNamed)
end sub

sub testChip()
    check("no offered value, no row", SubtitleChipText(invalid) = "")
    check("not an assoc array, no row", SubtitleChipText("track") = "")
    check("unknown state", SubtitleChipText(SubtitleChipUnknown()) = "Subtitles  ...")
    check("none state", SubtitleChipText(SubtitleChipNone()) = "Subtitles  None")
    check("a state of the wrong type, no row", SubtitleChipText({ state: 3 }) = "")
    check("a state not known, no row", SubtitleChipText({ state: "other" }) = "")
    full = { Language: "eng", TrackName: "u", Description: "eng" }
    forced = { Language: "fra", TrackName: "u", Description: "fra (forced)" }
    undetermined = { Language: "und", TrackName: "u", Description: "Subtitles" }
    check("a full track", SubtitleChipText(SubtitleChipTrack(full)) = "Subtitles  English")
    check("a forced track", SubtitleChipText(SubtitleChipTrack(forced)) = "Subtitles  French (forced)")
    check("a track without a language", SubtitleChipText(SubtitleChipTrack(undetermined)) = "Subtitles  Unknown")
    check("an unknown code", SubtitleChipText(SubtitleChipTrack({ Language: "xyz", TrackName: "u", Description: "xyz" })) = "Subtitles  Unknown")
    check("no entry is none", SubtitleChipText(SubtitleChipTrack(invalid)) = "Subtitles  None")
    check("an entry that is not an assoc array is none", SubtitleChipText(SubtitleChipTrack("x")) = "Subtitles  None")
    check("an entry with no fields is a track of Unknown language", SubtitleChipText(SubtitleChipTrack({})) = "Subtitles  Unknown")
    check("forced of the wrong type is not forced", SubtitleChipText({ state: "track", language: "eng", forced: "yes" }) = "Subtitles  English")
    check("track state reads its own fields", SubtitleChipTrack(forced).forced = true and SubtitleChipTrack(full).forced = false)
end sub
