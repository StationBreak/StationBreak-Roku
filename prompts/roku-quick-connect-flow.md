Write a Quick Connect sign-in flow for the Roku port as a PURE state machine in BrightScript (BrighterScript `.bs`), plus
headless tests. Two NEW files only. Do not edit any other file.

## Background (already in the repo, use these names)
- Results: `JfOk(value)` returns `{ ok: true, value: value }`; `JfFail(kind)` returns `{ ok: false, reason: kind, causes: [] }`.
  Error kinds used here: "QuickConnectDisabled", "NotFound", "HttpUnauthorized", "HttpForbidden", "Unknown".
- Request builders (src/source/jellyfin/JfRequests.bs), each returns `JfOk(request)`:
  `JfReqQuickConnectEnabled()`, `JfReqQuickConnectInitiate()`, `JfReqQuickConnectPoll(secret)`, `JfReqQuickConnectAuth(secret)`.
- Parsed answers the scene will hand back (the transport already parses them):
  - enabled:  `JfOk(true)` / `JfOk(false)`, or a failure
  - initiate: `JfOk({ secret: "...", code: "123456" })`, or a failure (QuickConnectDisabled for a refusal)
  - poll:     `JfOk(true)` approved / `JfOk(false)` not yet, or a failure (NotFound = expired; HttpUnauthorized/HttpForbidden = denied)
  - auth:     `JfOk(auth)` (auth = { accessToken, userId, serverId }), or a failure
- The reference flow (Vega quickConnect.ts, a port of QuickConnectFlow.kt): check enabled (false -> Failed QuickConnectDisabled);
  initiate (a refusal 401/403 -> Failed QuickConnectDisabled); show the code (CodeIssued); then every 5 s poll, at most
  300 s in total: approved -> authenticate with the secret -> SignedIn; not yet -> keep waiting (emit Waiting once, after
  the first unapproved poll); NotFound -> Expired; HttpUnauthorized/HttpForbidden -> Denied; any other failure -> Failed;
  time used up -> Expired.

## 1. NEW `src/source/jellyfin/JfQuickConnectFlow.bs`

The flow is driven by the caller. Each function returns a STEP: `{ flow: <new flow state>, action: <action> }`.
Actions (exactly one per step):
- `{ kind: "send", call: "enabled" | "initiate" | "poll" | "auth", request: <the JfOk(...) from the builder> }`:
  the caller sends `request.value` and later calls `JfQcOnAnswer(flow, answer, nowMs)` with the parsed answer.
- `{ kind: "wait", ms: <integer> }`: the caller waits, then calls `JfQcOnTick(flow, nowMs)`.
- `{ kind: "show", state: "CodeIssued", code: "123456" }`, then the caller calls `JfQcOnShown(flow, nowMs)`.
- `{ kind: "show", state: "Waiting" }`, then the caller calls `JfQcOnShown(flow, nowMs)`.
- `{ kind: "done", state: "SignedIn", auth: <auth> }` / `{ kind: "done", state: "Expired" }` / `{ kind: "done", state: "Denied" }`
  / `{ kind: "done", state: "Failed", reason: "<error kind>" }`: the flow is over.

Functions:
- `JfQcLimits()` returns `{ intervalMs: 5000, totalMs: 300000 }`.
- `JfQcStart(limits as dynamic, nowMs as dynamic) as object`: a bad limits value (not an associative array, non-integer,
  intervalMs < 1, totalMs < intervalMs) means the defaults; totalMs is capped at 600000. Returns the step that sends "enabled".
- `JfQcOnAnswer(flow as dynamic, answer as dynamic, nowMs as dynamic) as object`
- `JfQcOnTick(flow as dynamic, nowMs as dynamic) as object`: if the deadline has passed or no polls are left, `done Expired`;
  else `send poll`.
- `JfQcOnShown(flow as dynamic, nowMs as dynamic) as object`: after CodeIssued sets the deadline (nowMs + totalMs) and
  returns `wait intervalMs`; after Waiting returns `wait intervalMs`.
- `JfQcCancel(flow as dynamic) as object`: always `done Failed` with reason "Unknown" and the secret dropped (the caller
  ignores any later answer).
- `JfQcSecretFree(step as object) as boolean`: true when no ACTION of the step holds the secret except a poll/auth request
  (used by tests). The secret must NEVER appear in a "show" or "done" action, and is dropped from the flow state on done.

Rules: the flow state is an associative array the caller treats as opaque; never mutate the flow passed in (copy it).
An answer that is not `{ ok: ... }` shaped, or arrives in a phase that does not expect it, gives `done Failed` reason
"Unknown". The poll count is `totalMs \ intervalMs` (integer division) and the deadline both apply. Emit Waiting once
only. Use `JfOk`/`JfFail` shapes as above. Compare error kinds with `=` on strings.

## 2. NEW `tests/jfquickconnect.test.brs`

Headless tests in the style of the other `tests/*.test.brs` files (look at `tests/jfsession.test.brs`: a `Main()` that
runs checks, prints `PASS`/`FAIL <name>` lines and ends with `DONE <n> checks, <m> failed`). Cover: the happy path
(enabled -> initiate -> CodeIssued with the code -> wait -> poll false -> Waiting once -> wait -> poll true -> auth ->
SignedIn with the auth); enabled false -> Failed QuickConnectDisabled; initiate refused -> Failed QuickConnectDisabled;
poll NotFound -> Expired; poll HttpForbidden -> Denied; poll other failure -> Failed with its reason; deadline passed ->
Expired; poll count used up -> Expired; Waiting emitted only once over many polls; bad limits -> defaults; totalMs capped;
cancel -> Failed Unknown; an answer in the wrong phase -> Failed Unknown; the secret is in no show/done action (use
`JfQcSecretFree` on every step of every path); the flow passed in is not mutated.

BrightScript rules: no `then` on `if` lines; do not use box, pos, tab, run, eval, type, stop, next, step, exit, left,
rem, string as variable names; identifiers are case-insensitive (do not name a local like a function); use `\` for
integer division; `sub` for functions that return nothing. Synthetic data only (codes like "123456", secrets like
"synthetic-secret").
