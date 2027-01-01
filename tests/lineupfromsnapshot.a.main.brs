' The first half of tests/lineupfromsnapshot.test.brs, which holds the checks. Two halves, so that two CI shards share them: whole, they took most of the 80 minute job.
sub main()
    m.total = 0
    m.failed = 0
    testSnapshot()
    testTitles()
    testItemInfo()
    testRefusals()
    testOneStarter()
    testNarrowedKidsRecipes()
    testHousehold()
    testKidHoldMemo()
    testLineup()
    testChoices()
    testCustomChannels()
    testKeptLineup()
    testHeldEdit(SyntheticSnapshotOf().value, 1762578000000# + 80220000#)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
