# Session storage

The signed-in session is kept in the channel's **registry** (`roRegistrySection`, section `stationbreak.session`), which is
the platform's per-channel storage on a Roku. There is no other store used on this device, and this app adds no encryption of its
own on top of it: the token is as safe as the platform's registry is. The registry is private to the channel, is not readable by
other channels, and is removed with the channel.

Code: `src/source/platform/SessionStore.bs` (the registry calls, through an object it is given) and `src/source/jellyfin/JfSession.bs`
(what a session is and what is trusted on reading it back).

## Exactly what is stored

All values are text. One session is these nine keys (`JfSessionKeys()`):

| key           | value                                                                                  |
| ------------- | -------------------------------------------------------------------------------------- |
| `v`           | the stored format, `1`; any other value reads as no session                            |
| `scheme`      | `http` or `https`                                                                      |
| `host`        | the server's host as the address parser read it                                        |
| `port`        | the port, digits                                                                       |
| `subpath`     | the server's base path, empty or `/a/b`                                                |
| `viaFallback` | `1` when the app chose http after https failed, else `0`                               |
| `ack`         | `1` when the user confirmed the unencrypted connection to exactly this address, else `0` |
| `userId`      | the signed-in user's id (32 lower-case hex)                                            |
| `token`       | **the access token**, a secret                                                         |

Outside the session, under its own key:

| key        | value                                                                                              |
| ---------- | -------------------------------------------------------------------------------------------------- |
| `deviceId` | an install id (32 lower-case hex), made once from the platform's random UUID and kept for good |

Never stored: the password, the user name, the Quick Connect secret, any server text, any URL with a query.

## Behaviour

- **Read** (`SessionStoreRead`): every value is re-checked as a whole (the address through `JfServerAddress`, the id, the token
  length, the format). A store that fails any check, or lacks any key, is no session: the app asks for sign-in.
- **Write** (`SessionStoreWrite`): the session is checked first, then the registry's free space is checked (`GetSpaceAvailable()`, see
  "The registry budget" below), then every key is written and the section flushed. If any step fails, the PREVIOUS stored session is put back
  when it was a valid one (a failed write never clears a session that was still good), and otherwise every key of the session is deleted, so a
  half-written session is never left to be read.
- **Clear** (`SessionStoreClear`, sign-out): deletes the nine keys and flushes. The device id stays, so a new sign-in is the same device
  to the server.
- **Device id** (`SessionStoreDeviceId`): the one kept, else a new one made and flushed. If it cannot be kept, none is used (a device id
  that changes on every launch would fill the server's device list).

## Sign-out

On the live screen the guide's Sign out row asks "Sign out?" with "Stay signed in" (focused) and "Sign out". Choosing Sign out confirms: clears the registry at once, asks the server
to revoke the token without waiting for the answer (`POST Sessions/Logout`, best effort), stops the picture and starts the sign-in again.
The key is this port's own choice (there is no settings screen yet; the reference does not specify one for this device).

## In memory

While signed in the session is held inside `SignInScene` and is not an interface field (any component can read a field). The rest of the
app gets `m.global.session = { baseUrl, token, deviceId }`, set on sign-in and to `{}` on sign-out. A clear that fails at sign-out
(`SessionStoreClear` returns false) shows a fixed error, never "signed out", and is tried again before the next sign-in.

## The registry budget

The registry is small ([32 KB after zlib compression](https://developer.roku.com/docs/references/brightscript/components/roregistry.md) for the whole channel) and the session shares it with the viewer's channel choices
(`stationbreak.lineup`, one value per account, up to 4,096 characters each, kept after sign-out). So that a full registry cannot sign the viewer
out (#135, #93):

- The session write checks the free space first. When it is short, the **oldest other account's** choices are evicted (never the signing-in
  account's), one value at a time, until it fits, but only when evicting every other account's values could make it fit: a write that cannot fit by the
  measured space never costs another account its choices. A write or flush that still fails (the registry may count each entry's own overhead, a device check) is
  retried after one more eviction, up to eight times, but only while the measured free space is within the session plus a small slack and an
  estimate of the registry's per-entry overhead (`RegistryBudgetSlack()`, `RegistryBudgetEntryOverhead()`): a failure with more room than that, or
  with space that cannot be measured, evicts nothing.
- The old token is removed first and the keys are written with the **token last**, the flush happens only after every key was written, and a failed write puts the previous valid
  session back (the token first removed and written last). When even that cannot be done every key is deleted: a sign-out in that rare case, never
  a token beside another session's address.
- A choices write must leave a **reserve** (`RegistryBudgetReserve()`, 4,096 bytes: the largest session, about 3.6 KB, from the token, the base path, the host, the ids and the key names) free, evicting older
  accounts' values to do it, and is refused when it cannot.
- The reserve is enforced live against `GetSpaceAvailable()`; the cap of three accounts is hygiene (#93), not a guarantee that three full accounts plus
  the reserve fit.
- Only **three accounts'** choices are kept (`ViewerChoicesMaxAccounts()`); a write for a fourth evicts the oldest. "Oldest" is an order list
  (`order`, the account keys space-separated, oldest first) kept in the choices section; a value in no list (written before the list existed)
  counts as older than any listed one.
- Item ids and other choices that later stores add (captions, docs/design/subtitles-chip.md) join the same budget; they are kept after
  sign-out too.

The viewer settings (`stationbreak.prefs`) keep the same reserve: a write that would not leave it free is refused and the old setting stays.

Code: `src/source/platform/RegistryBudget.bs`, `src/source/app/ViewerChoicesOrder.bs`.

The viewer's own channels (`custom.<server>.<user>` in the same section, `app/CustomChannels.bs`, #67) are kept there too: up to 20
channels and 8,192 bytes per account. A write keeps the session's reserve. The budget never evicts them. Nothing writes them yet.

## The library choice

Which libraries of the server the viewer chose to build channels from is kept per account, next to the channel choices (`LibraryChoiceStore.bs`, rules in
`LibraryDefaults.bs`, #233 on the Fire TV side; the account key shape is `AccountKey.bs`).

| section               | key                             | value                                                                                                                          |
| --------------------- | ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `stationbreak.lineup` | `libraries.<serverId>.<userId>` | the line `libraries 1`, then one library id (32 lower-case hex) per line, each once, at most 32, each line ended by a line feed |
| `stationbreak.lineup` | `household.<serverId>.<userId>` | the lines `household 1` and `off`, each ended by a line feed; stored only when "Use my collections" is off (on is nothing stored) |

The `household` value is the same kind of thing: anything but exactly that text reads as on, never as off, a new sign-in deletes it, and other accounts' flags are given up first when the registry is full. For the `libraries` value: nothing else is in it: no token, URL, address, name or credential. An absent, empty or unreadable value is one state, "no choice", which goes to the
first pick on the picker and never reads as "all libraries". A write replaces the whole value, answers with a reason word (`saved`, `invalid`,
`noRoom`, `failed`) and leaves the account as it was when it fails.

The write is internal to the app seam: `LibrarySetupSave(serverId, userId, ids)` opens the section and the registry itself and builds the budget for the account (`AccountValuesBudgetNew`, which is invalid for a non-canonical account, so there is nothing to write or evict for it), like the channel-choice writes do, so what gives
way when the registry is full is decided in one place (`AccountValuesBudget.bs`): other accounts' library values first, then the oldest other
account's channel choices. The reserve kept free is never less than the real one. The store refuses (`invalid`) a budget that is not for the account
being written, and it evicts from the section it writes to, whatever section the budget names. A budget for a non-canonical account gives up nothing,
and the helpers that list other accounts' library values list nothing for an empty or non-key keep key. A library write may evict other accounts' channel choices as a last resort (library values first): the picker save is a launch prerequisite, because nothing is fetched until a choice is stored, so a "no room" there would leave the viewer stuck on the picker, which costs more than another account's channel edits. There is no cap on accounts: a value is at
most about 1.1 KB and a full registry is relieved by those evictions.

Every interactive sign-in clears the account's value (`LibraryChoiceClear`, called once in `SignInScene.onAuthenticated`; an expired session signs out
first and the app keeps no password, so there is no silent re-auth). Switch user will call it when that flow exists. Sign-out and an account switch
never do.

## The first visit's flag
The guide shows a welcome note over an account's first tune (Fire: `GuideOpening.firstVisit`, derived from "no saved last channel"; Roku keeps no last channel). Code: `src/source/platform/FirstVisitStore.bs`.
- **One value, bounded.** Its own section `stationbreak.firstvisit`, one key `seen`, the stamp `firstvisit.<serverId>.<userId>` (the account key shape) of the account that was last given the note. It is kept after sign-out and after an account switch and never cleared (like the channel choices in `stationbreak.lineup`); it only names the last account that got the note. About 80 characters whatever the number of accounts, so it is outside the account budget (no eviction, nothing to evict). No token, address, name or credential is in it.
- **Known deviation from Fire:** the value is one slot, so when another account is given the note it takes the slot and the first account sees the note once more on its next first tune (a TV with several accounts). A per-account store would join the account budget and its eviction policy; that is a bigger change, left for a decision.
- **Fail quiet.** A note is never a nag: an account that is not canonical, a registry that cannot be measured or cannot keep `RegistryBudgetReserve()` free after the write (the session's room), a refused write or a refused flush (the previous value is put back) all give no note and no guide opening.
- **One caller.** `FirstVisitTake(serverId, userId)` opens its own section and registry; only `LiveScene.openFirstVisitGuide` calls it (a runner pin), on the first tune of a lineup. Tests: `tests/registrybudget.test.brs` `testFirstVisit` over the stand-in registry.

## The first sync's flag
The sync screen has to know a first sync before the server answers (#366), and the kept library (`cachefs:/`) does not survive a reboot. Code: `src/source/platform/FirstSyncStore.bs`.
- **One value, bounded.** Its own section `stationbreak.firstsync`, one key `done`, the user ID of the last account whose sync finished (32 characters). The user ID alone, because the session holds it from the start and the server ID is only known once the server answers. Outside the account budget. No token, address or name.
- **Written** by `SnapshotTask` after a full walk, and on a kept-library hit (installs that kept a library before the flag existed).
- **Known limit:** one slot, so with several accounts on one TV an account that another has synced after reads as not done until its next sync finishes.
- **Fail to "not done".** A missing, damaged or unsaved flag only means the load is treated as a first one. Sign-out keeps it.

## The kept paused place (Roku item 6, 6e-2)
Fire keeps a paused place for 60 minutes after the screen stops (ADR-0021). On Roku Home gives the channel no event and a relaunch is a cold start (device finding, 6e-2), so the place is written while the viewer is paused and read at launch. Code: `src/source/playback/PausedPlace.bs` (the record and its fail-closed text, 6e-1) and `src/source/platform/PausedPlaceStore.bs` (the slot). `LiveScene.bs` is the only caller (6e-3, runner-pinned): it saves on a pause and on a settled step while paused (never more often than `PausedPlaceMinSaveMs()` = 2 s, with a trailing save), clears on play, go-live, catch-up, a new tune, sign-out and whenever it stops a stream while THIS process holds a place (`PausedPlaceStopClears`: a cold launch holds none yet, so the library load's stop leaves the slot for the launch plan, and the guide's Exit keeps the place for its hour), and at the first tune of a launch (no deep link) loads the slot, lets `PausedPlaceLaunch` decide, and either restores the place (paused at its first frame) or clears a slot that cannot be resumed.
- **One value, bounded.** Its own section `stationbreak.pausedplace`, one key `place`, the value `<owner>:<text>`: at most 192 characters whatever the number of accounts, so it is outside the account budget (no eviction). The text is `PausedPlace.bs`'s (channel id, block bounds, media offset and position, saved-at, and a 16 digit FNV-1a 64 fingerprint of the item id). The owner is 16 hex digits, the FNV-1a 64 of the stamp `pausedplace.<serverId>.<userId>`, so another account never reads it and no id is stored. No token, address, title, raw item id or credential is in it. One slot: another account's save takes it.
- **Write rate.** A registry write plus `Flush` of a changed value is about 10 ms on a device. `PausedPlaceStoreSaveIn` writes and flushes nothing when the stored value is exactly the one passed, but that shortcut seldom fires: the saved-at is in the text, so a later pause or step is a different value. The real limit is the caller's debounce: the scene (6e-3) saves on a pause and on a SETTLED step, never on each key repeat, and keeps a minimum interval between saves (pinned there). Every changed write is followed by `Flush` (a write in the last fraction of a second before Home persisted in 3 of 3 samples without it, which is not relied on).
- **Fail quiet and closed.** A non-canonical account, text that `PausedPlaceDecode` would refuse (checked at the caller's clock before anything is written), a registry that cannot be measured or cannot keep `RegistryBudgetReserve()` free after the write, a refused write or a refused flush (the previous value is put back) all answer false. `PausedPlaceStoreLoadIn` answers `invalid` for anything that is not exactly this account's place inside the 60 minute hold: a damaged slot, another owner, an over-long value, an expired or future-dated place. The hold uses the wall clock (a relaunch loses the monotonic one).
- **Cleared** by `PausedPlaceStoreClear`: the slot is deleted and flushed, and it answers TRUE only when that is on disk. A registry that is not one, or a refused flush, answers false (the old place may still be on disk), and the caller must treat false as NOT cleared. Clearing an empty slot writes nothing and answers true. 6e-3 calls it on play and on sign-out, and at launch when a load answered invalid for a slot that is not empty; until then nothing writes the slot. The clock argument of save and load may be any number type and is refused (save false, load invalid) when it is not a number, so a missing clock cannot crash a cold start. A refused flush whose put-back write is also refused deletes the slot instead of leaving the new value in memory. Tests: `tests/registrybudget.test.brs` (`testPausedPlaceStore`, section 7n).

## The cold-start record (#259)

The system can remove `cachefs:/` (the kept library) between launches; only the registry stays. So that a cold start can still tune at once, the next few hours of the shown channels are kept in the registry (`src/source/app/KeptTune.bs`, `src/source/platform/KeptTuneStore.bs`).

- **One value.** Section `stationbreak.tune`, key `tune`: at most `KeptTuneMaxChars()` (8,000) characters before compression. It holds the server and user IDs, the Family Mode record it was made under, channel numbers, ids, names and mark keys, and per programme its item ID, runtime and title. No token, address or account name.
- **Budget.** A write must leave twice the session reserve (8,192 bytes) free; otherwise the slot is emptied. It is a cache: other stores come first.
- **Reach.** Every channel for the longest of 6 h, 3 h, 1 h, 20 min or the current programme that fits, starting from the channel being watched; if even the current programmes do not all fit, the far channels are left out.
- **Writes.** When a lineup arrives, at most every ten minutes. **Cleared** at sign-out and when the library choice changes. Ignored for another account or another Family Mode record.
- **Use.** Once per run, at a cold start with no deep link: the last channel plays from the record (Back opens a guide over the record's hours; Channels waits for the library), and the real lineup takes over when it arrives, retuning only if something else is on.

## The last channel

- **One value, bounded.** Its own section `stationbreak.lastchannel`, one key `channel`: `<account stamp>|<number>|<channel id>`. One slot, as the first visit's flag: another account's tune takes it. Kept after sign-out, as Fire's. No token, address, name or title is in it.
- **Writes.** On a settled tune, only when the value changes, keeping the session's reserve (`RegistrySlotWriteIn`).
- **Code.** `src/source/platform/LastChannelStore.bs`; the choice at launch is `SittingChannel` (`src/source/app/FirstChannel.bs`). Tests: `tests/firstchannel.test.brs`.
