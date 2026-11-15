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
