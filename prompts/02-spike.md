Implement issue #2 of this repo (text in docs/issues/, file starting with its number), a spike. Follow CONVENTIONS.md. The issue text:

**Goal:** decide how the port does unsigned 64-bit arithmetic, with numbers from a device.

BrightScript has a 64-bit `LongInteger`, but its overflow, shift and comparison behaviour for unsigned
64-bit maths is not documented well enough to trust. Decide the representation by experiment:

1. Implement `splitmix64` and `fnv1a64` twice: (a) on `LongInteger`, (b) on two 32-bit halves.
2. Run both against every case in `splitmix64.json` and `fnv1a64.json`, headless and on a device.
3. Time both: 100,000 `splitmix64` calls on the device.
4. Measure the scheduler-shaped load: sort 10,000 synthetic items by a 64-bit key (hash-keyed ordering,
   ADR-0002 §3) on the device, with the chosen representation.

Record results in `docs/spikes/64bit.md`. If (a) passes every vector on the device, use it; else (b).
If step 4 takes longer than ~5 s on a low-end device, flag it on this issue: building every channel's day on the
TV may need a different plan (fewer days built ahead, building in a Task node over time, or a companion server).
That last choice is the owner's, not the builder's.

This is a spike: code may be thrown away. Only the decision and the measurements must survive.

Put spike code under `spike/64bit/` with a script that runs the vector checks and timings headless, and a way to run the same checks on the device that prints results to the debug console. Write `docs/spikes/64bit.md` with a results table left blank for the device numbers; a human runs it on the device and fills them in. Do not start any other issue.
