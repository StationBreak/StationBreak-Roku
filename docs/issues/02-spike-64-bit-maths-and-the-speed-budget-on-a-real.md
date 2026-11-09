# #2 Spike: 64-bit maths and the speed budget on a real device

Mirror of GitHub issue #2 (the GitHub issue is the tracker; this copy is for tools without GitHub access).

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
