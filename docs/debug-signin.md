# Debug-only password sign-in

## What it allows

A password sign-in (`Users/AuthenticateByName`) is refused on the Roku transport (`TransportUnsafe`): `roUrlTransfer` follows redirects,
the code cannot refuse one or see the final URL (it sees a redirect only afterwards, through the `Location` header), and a followed redirect carries the password body to
another host: measured on a device, a cross-origin 307/308 is followed and the body re-sent (`JfTransportPlan.bs`, owner decision of 2026-11-14; ADR-0016, `JfRequests.bs`). The refusal stays in every default build and every release build.

A **debug sign-in build** relaxes exactly one thing, so a developer can sign in to a throwaway test server while the password question
is open (`docs/spikes/device-checklist.md`, "Redirects"):

- Only the **password sign-in** is allowed. The Quick Connect sign-in is not part of this allowance: it is allowed in every build by the owner decision of 2026-11-14 (`JfQuickConnectSignInAllowed`, `JfTransportPlan.bs`); every other body secret is still refused. Token calls (libraries, items, PlaybackInfo)
  are unchanged, and the probe is unchanged.
- Only to a **private IP-literal host**: IPv4 RFC 1918 (`10/8`, `172.16/12`, `192.168/16`), loopback (`127/8`, `::1`), link-local
  (`169.254/16`), as `JfHostClass` classes them, written as an IP address. A name is never covered: not `nas` (single label), not
  `box.local`, not `router.home.arpa`, not a public name or address. Over `http` or `https`.
- Every other check still applies (cleartext confirmation for a fallback address, address validity, session rules).
- After the response, a **3xx status or a `Location` header** is failed as `Redirected` and nothing is stored. (This check is made in every
  build.) A followed redirect is seen only AFTER it was followed: `roUrlTransfer` reports the final status but exposes the first (3xx) response's headers, so
  its `Location` header is visible and fails the answer as `Redirected` (measured, per `TaskTransfer.bs` and `JfDebugSignIn.bs`). Nothing is stopped and no
  final URL is available: for a 307/308 (the case measured) the password body has already been sent to the redirect target by then, which is why this is for a throwaway server only.
- Where a password would be refused (every release build, and a debug build to any other host), the sign-in screen does not ask for one: it
  says to turn on Quick Connect (`JfCanSendPassword`).
- The sign-in dialogs show a fixed line: "Debug build: password sign-in to a local test server only."

- **The server-id binding gives no protection here.** After a sign-in the app compares the server id in the answer with the probe's, and on a
  mismatch revokes the issued token and keeps nothing. But `roUrlTransfer` follows redirects and the probe's id is public data (any server
  can repeat it), so a followed redirect to another server that repeats the id passes the check. In a debug build the binding is
  bookkeeping, not a defence.

The decision is pure and tested: `src/source/jellyfin/JfDebugSignIn.bs`, `tests/jfdebugsignin.test.brs`.

## Why, and what it is for

Redirect behaviour of `roUrlTransfer` is only partly measured (the #123 batch reported Authorization dropped on a cross-origin redirect, kind of origin change not recorded; an earlier measurement, recorded in `JfTransportPlan.bs`, found that a cross-origin 307/308 re-sends the POST body). This is a developer aid for a **throwaway server with synthetic media and generated
credentials**. Never use a real library, a real account or a real password with it. It is not a finding that the transport is safe.

**It must be removed or re-justified by the owner** (the checklist item "Redirects": the follow, the body re-send and what the headers expose are recorded in the code; the Authorization case per origin kind is still open): delete the `#if SB_DEBUG_SIGNIN`
code, `JfDebugSignIn.bs`'s profile and the `bs_const`, or replace it with the measured rule.

## How a developer turns it on

One compile-time switch: `bs_const` `SB_DEBUG_SIGNIN`, `false` in the committed `src/manifest`. The allowance code in `source/jellyfin/JfTransportPlan.bs` and
`SignInScene.bs` is inside `#if SB_DEBUG_SIGNIN`, so a default build does not contain the call that asks for it (the pure functions in
`JfDebugSignIn.bs` are compiled in and unused there). The same switch makes `source/main.bs` read the demo launch arguments
`streamUrl`, `streamFormat`, `startOffsetMs` and `syntheticLibrary`; a default build ignores them.

```
SB_DEBUG_SIGNIN=1 node scripts/build.js     # or: npm run build:debug
npm run deploy -- --debug                   # or SB_DEPLOY_DEBUG=1 npm run deploy
```

The debug build leaves a marker (`out/.roku-deploy-staging/.debug-signin`). `scripts/deploy.js` refuses to sideload a staging folder with
the marker unless `--debug` (or `SB_DEPLOY_DEBUG=1`) is given, and prints a fixed warning when it does; it never prints the device address or
password. `npm run build` (and any default build) removes the marker.

`scripts/build.js` reads `SB_DEBUG_SIGNIN=1` and passes `bs_const` `SB_DEBUG_SIGNIN=true` to `bsc` through a generated config under `out/`
(`out/bsconfig.debug-signin.json`, not committed). The committed manifest is never edited, and `npm run build` never turns it on. Build the
default again (`npm run build`) before anything else that is meant to be a default build.

The test runner (`7k`) fails if the committed manifest does not say `bs_const=SB_DEBUG_SIGNIN=false`, or if any source other than
`source/jellyfin/JfTransportPlan.bs`, `SignInScene.bs`, `JfDebug.bs` and `main.bs` uses `SB_DEBUG_SIGNIN` in an `#if`, `#elseif` or `#const`, or if `bsconfig.json` overrides the manifest.

## Sign-in preset (no typing on the remote)

For device test runs against the throwaway server, a debug build can sign in without typing:

1. `node scripts/debug-preset.js <throwaway credentials.env> http://<private IPv4>[:port]` writes `debug-preset.local.json`
   (git-ignored, mode 600) with the throwaway server's non-admin user. Nothing is printed.
2. `npm run build:debug` packages it as `pkg:/debug-preset.json`, only in a debug build and only when the address is `http://` to a
   private IPv4 literal. `npm run build` removes it.
3. `npm run deploy -- --debug`. The sign-in screen then fills the address, user name and password from it. The cleartext
   confirmation still has to be answered (OK on the remote, or an ECP keypress).

Throwaway server, synthetic media and generated credentials only. The password is in the sideloaded package on the device; never use
a real one. The deploy keeps no copy of the package on disk. If the preset is refused (wrong password), the next attempt asks for typed
values instead of resending it. When done: delete `debug-preset.local.json`, `npm run build`, and redeploy, so the device holds no preset.
