' JellyfinTask and ReportTask, run: the compiled component scripts, with the calls they make stood in for (#395).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' Stands in for the transport: records what the node still held when the call ran, and what the call was given.
function JfRunCall(request as object, session as object, kind as string, args as object) as object
    m.held = m.top.request.count() + m.top.session.count() + m.top.args.count()
    m.given = request.path + " " + session.token + " " + kind + " " + args.id
    return { ok: true, value: "answer" }
end function

function taskStoredSession() as dynamic
    m.reads = m.reads + 1
    return invalid
end function

' Stands in for the worker: when the next check-in falls due, relative to now.
function ReportWorkerNextTickAt(worker as object) as dynamic
    if worker.inMs = invalid then return invalid
    return reportNowMs() + worker.inMs
end function

sub main()
    m.total = 0
    m.failed = 0

    m.top = { request: { path: "/Items" }, session: { token: "synthetic" }, parser: "items", args: { id: "7" }, result: invalid }
    execute()
    check("the request, session and args are off the node before the call runs", m.held = 0)
    check("the call still gets them", m.given = "/Items synthetic items 7")
    check("its answer is the result", m.top.result.ok and m.top.result.value = "answer")

    m.reads = 0
    m.top = { observed: [], observeField: sub(name, port)
            m.observed.push(name)
        end sub }
    runReports()
    check("with no stored session the reporter listens, reads once and ends", m.reads = 1 and m.top.observed.join(",") = "event")

    check("with no check-in due it waits a minute", reportWaitMs({ inMs: invalid }) = 60000)
    check("a check-in already due still waits 50 ms", reportWaitMs({ inMs: -5000# }) = 50)
    check("a far one is capped at a minute", reportWaitMs({ inMs: 600000# }) = 60000)
    soon = reportWaitMs({ inMs: 20000# })
    check("a near one is waited for", soon > 18000 and soon <= 20000)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
