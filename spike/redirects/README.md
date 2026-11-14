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
