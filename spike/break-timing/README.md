# Break-fit timing (device spike)

Times the rules format 5 best-fit (`SchedBestFit` / `SchedBestGroupedFit` in `src/source/core/Breaks.bs`) on a device:
the open item from the security review of the spread day end, "Time one worst-case off-grid day on a low-end device
before shipping."

Worst case: 64 candidates (the cap), even whole-second weights and an odd budget, so the exact budget is never reached
and the early stop never fires. Budgets: one day (86399 s), half a day, and one break gap (9001 s). Plus short items
(most sums per step) and a mixed pool (the usual case, where the early stop can fire). Synthetic weights only.

## Run
1. `bash spike/break-timing/make-zip.sh` (copies the current `Breaks.bs` in as `Breaks.brs`) gives `out/break-timing.zip`.
2. Sideload it as the dev channel (it replaces the installed dev app) and launch it.
3. Read the `TIMING` lines on the debug console (`telnet <roku> 8085`) up to `DONE`.
4. Redeploy the app afterwards.

Record the device model, OS version and the `TIMING` lines; never an address.

## Result (Roku Streaming Stick, OS 15.3.4 build 116, 2026-11-15)

No crash, no watchdog text. Milliseconds, three runs each:

| Case | Budget (s) | Best (s) | ms |
| --- | --- | --- | --- |
| even-plain | 86399 | 86398 | 2404 / 2418 / 2443 |
| even-grouped | 86399 | 86398 | 877 / 862 / 834 |
| even-plain | 43199 | 43198 | 1161 / 1141 / 1130 |
| even-grouped | 43199 | 43198 | 190 / 192 / 200 |
| even-plain | 9001 | 9000 | 61 / 61 / 61 |
| even-grouped | 9001 | 8890 | 3 / 3 / 3 |
| even-short | 86399 | 62676 | 1145 / 1143 / 1131 |
| mixed | 86400 | 86400 | 691 / 676 / 691 |

Reading: one fit costs about 28 ms per thousand seconds of budget at the 64-candidate cap, worst case. A spread day end
makes at most two plain fits on the grid step (`SchedSpreadOnGrid`: fresh, then all) and two in the break step
(`SchedSpreadBreaks`), or one grouped fit in each, so the worst channel-day is about 4 x 2.4 s, around 10 s, and that
only when a whole day is leftover. A leftover of one break gap (2.5 h) costs about 0.25 s per channel-day. The fits run
in `LineupTask` (a Task thread, not the render thread), and `LineupFromSnapshot` stops starting new work after its
120 s budget, so the worst case delays the lineup but cannot freeze the UI.
