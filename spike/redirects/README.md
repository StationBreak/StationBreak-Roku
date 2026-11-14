# Redirect probe (device spike)

Measures what `roUrlTransfer` does with HTTP redirects, the open item "Redirects" in `docs/spikes/device-checklist.md`.
Until it is measured, every request with a secret in its body (a password or a Quick Connect sign-in) is refused with
`TransportUnsafe` (`JfTransportProfile` in `src/source/jellyfin/JfTransportPlan.bs`).

## Questions
1. Does `roUrlTransfer` follow a 3xx at all, and can a 3xx status ever reach the code?
2. Is `Authorization` re-sent to another origin (another port counts)?
3. Is a POST body re-sent there on 307/308 (and on 301/302/303)?
4. What does the event expose about where the transfer ended (headers, response code, target IP, failure reason)?

## Run
1. On a machine on the Roku's network: `python3 tools/redirect-probe/server.py 18080` (origin A on 18080, origin B on 18081).
2. Zip `spike/redirects/` (`manifest` and `source/` at the zip's root) and sideload it as the dev channel.
3. Launch it with the probe's address: `curl -d '' "http://<roku>:8060/launch/dev?base=http%3A%2F%2F<probe-host>%3A18080"`.
4. Read the `PROBE` lines on the debug console (`telnet <roku> 8085`) and the probe's own lines.

Record only codes, the `/echo` facts and header names, never an address. Redeploy the app afterwards.

The token (`synthetic-probe-token`) and secret (`synthetic-probe-secret`) are fixed synthetic strings.

## Result (Roku Streaming Stick, OS 15.3.4, 2026-11-14)

Probe on the test laptop's LAN (origin A port 18080, origin B port 18081), the channel launched with `base=`.

| Request | Final code | Answered by | Method there | Authorization there | Body there |
| --- | --- | --- | --- | --- | --- |
| GET / POST `/echo` (control) | 200 | A | as sent | yes | POST: yes |
| GET / POST cross-origin 301, 302, 303 | 200 | B | GET | **no** | **no** (POST became GET) |
| GET cross-origin 307, 308 | 200 | B | GET | **no** | none |
| POST cross-origin 307, 308 | 200 | B | **POST** | **no** | **yes (the marker arrived)** |
| GET / POST same-origin 302 | 200 | A | GET | yes | no |
| GET / POST same-origin 307 | 200 | A | as sent | yes | POST: yes |

1. `roUrlTransfer` follows every 3xx itself; the code only ever sees the final status (here 200).
2. `Authorization` is dropped on a cross-origin redirect and kept on a same-origin one.
3. A POST body is re-sent to the other origin on 307 and 308 (on 301/302/303 the POST becomes a body-less GET).
4. The event's response headers are the FIRST response's: a redirect shows a `location` header name (absent on a
   direct answer) while the code is the final one. The target IP is readable. So a redirect is detectable, but only
   after the request (and any body) has been sent.

Consequence: a password or Quick Connect secret in a POST body follows a 307/308 to another origin. The transport is not
"shown to refuse redirects"; `JfTransportProfile` stays `refusesRedirects: false`. Any allowance for body-secret calls
needs its own mitigation and a security review.
