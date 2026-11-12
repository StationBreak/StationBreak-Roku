# Debug-only password sign-in

## What it allows

A password sign-in (`Users/AuthenticateByName`) is refused on the Roku transport (`TransportUnsafe`): `roUrlTransfer` follows redirects,
nothing found so far lets the code refuse one or see where a transfer ended, and a followed redirect could carry the password body to
another host (ADR-0016, `JfRequests.bs`). The refusal stays in every default build and every release build.

A **debug sign-in build** relaxes exactly one thing, so a developer can sign in to a throwaway test server before the redirect
measurements exist (`docs/spikes/device-checklist.md`, "Redirects"):

- Only the **password sign-in** is allowed. A Quick Connect secret in a body is still refused. Token calls (libraries, items, PlaybackInfo)
  are unchanged, and the probe is unchanged.
- Only to a **private IP-literal host**: IPv4 RFC 1918 (`10/8`, `172.16/12`, `192.168/16`), loopback (`127/8`, `::1`), link-local
  (`169.254/16`), as `JfHostClass` classes them, written as an IP address. A name is never covered: not `nas` (single label), not
  `box.local`, not `router.home.arpa`, not a public name or address. Over `http` or `https`.
- Every other check still applies (cleartext confirmation for a fallback address, address validity, session rules).
- After the response, a **3xx status or a `Location` header** is failed as `Redirected` and nothing is stored. (This check is made in every
  build.) A redirect that `roUrlTransfer` followed to a 2xx leaves no mark the code can see, so it is **not detected**: that is the open
  measurement, and why this is for a throwaway server only.
- The sign-in dialogs show a fixed line: "Debug build: password sign-in to a local test server only."

The decision is pure and tested: `src/source/jellyfin/JfDebugSignIn.bs`, `tests/jfdebugsignin.test.brs`.

## Why, and what it is for

Redirect behaviour of `roUrlTransfer` is unmeasured. This is a developer aid for a **throwaway server with synthetic media and generated
credentials**. Never use a real library, a real account or a real password with it. It is not a finding that the transport is safe.

**It must be removed or re-justified once the device measurements exist** (the checklist item "Redirects"): delete the `#if SB_DEBUG_SIGNIN`
code, `JfDebugSignIn.bs`'s profile and the `bs_const`, or replace it with the measured rule.

## How a developer turns it on

One compile-time switch: `bs_const` `SB_DEBUG_SIGNIN`, `false` in the committed `src/manifest`. The allowance code in `JellyfinTask.bs` and
`SignInScene.bs` is inside `#if SB_DEBUG_SIGNIN`, so a default build does not contain the call that asks for it (the pure functions in
`JfDebugSignIn.bs` are compiled in and unused there).

```
SB_DEBUG_SIGNIN=1 node scripts/build.js     # or: npm run build:debug
npm run deploy                              # sideloads out/.roku-deploy-staging, as for any build
```

`scripts/build.js` reads `SB_DEBUG_SIGNIN=1` and passes `bs_const` `SB_DEBUG_SIGNIN=true` to `bsc` through a generated config under `out/`
(`out/bsconfig.debug-signin.json`, not committed). The committed manifest is never edited, and `npm run build` never turns it on. Build the
default again (`npm run build`) before anything else that is meant to be a default build.

The test runner (`7k`) fails if the committed manifest does not say `bs_const=SB_DEBUG_SIGNIN=false`, or if any source other than
`JellyfinTask.bs` and `SignInScene.bs` uses `#if SB_DEBUG_SIGNIN`.
