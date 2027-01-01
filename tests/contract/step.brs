' Driven by sync.js: replays recorded server answers through the shipped sync core. brs has no network, so the run that meets a request with no
' answer yet prints it (NEXT, URL, HDR lines) and ends; sync.js sends it and runs this again. ContractRuns() is generated.
sub main()
    session = ContractSession()
    kept = invalid
    for each one in ContractRuns()
        choice = { state: "absent", ids: [] }
        if one.refresh
            current = JfSnapshotBegin(session, choice, kept, ContractAtMs())
        else
            current = JfSnapshotStart(session, choice)
        end if
        used = 0
        while current.kind = "request"
            plan = JfPrepareCall(current.request, session, JfTransportProfile())
            if not plan.ok
                print "ERROR plan " + plan.reason
                return
            end if
            if used = one.answers.count()
                print "NEXT " + plan.value.method
                print "URL " + plan.value.url
                for each name in plan.value.headers
                    print "HDR " + name + ": " + plan.value.headers[name]
                end for
                return
            end if
            answer = one.answers[used]
            used = used + 1
            response = JfAnswerOf(answer.status, answer.body, invalid, plan.value.maxBodyBytes)
            result = JfParseAnswer(current.parser, response, current.args)
            current = JfSnapshotStep(current.state, result, JfSentBytes(answer.body, invalid))
        end while
        if current.kind <> "done"
            why = current.kind
            if current.kind = "failed"
                why = why + " " + current.failure.reason
            end if
            print "ERROR " + why
            return
        end if
        ' The kept file's own encoder. One fixed time for the comparison, so a refresh and a full read of the same library give the same text.
        print "ENC " + SnapshotCacheEncode("contract", 0#, current.raw)
        kept = SnapshotCacheDecode(SnapshotCacheEncode("contract", ContractSavedAtMs(), current.raw), "contract")
        if not kept.ok
            print "ERROR kept text did not decode"
            return
        end if
    end for
end sub
