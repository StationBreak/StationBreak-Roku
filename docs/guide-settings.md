# Guide menu and Settings: Fire against Roku (#264)

Fire (`GuideMenu.kt`, `GuideSettingsSheet.kt`, strings at the pinned Fire commit): a left sheet over the dimmed guide. The menu has About (this channel), Channels, Settings and Exit. Settings holds rows under flags: Picture, Playback, Library, Account, Family Mode, Privacy, Help. Roku: the same menu as a left sheet since #291, now About <channel>, Channels, Settings, Exit; Settings opens a second sheet with Libraries, Update library, User guide and Sign out (Changing channel is in; no Appearance, Screen fit, Volume or Family rows yet).

## Row by row

| Fire row | Roku today | Status | Note |
| --- | --- | --- | --- |
| Menu: About (this channel) | About <channel> | partial | Opens the channel's properties sheet (#270), a panel of the Channels screen; dismissing it returns to the guide, as Fire's does, on the playing channel (Fire keeps the row you came from). It shows What it plays and How it runs (order, new-day time and the matching code); What it holds is not ported yet |
| Menu: Channels | Channels chip | done | |
| Menu: Settings (sheet) | menu sheet (#291) and Settings sheet | partial | Both sheets and the scrim are built; Back on the Settings sheet returns to the menu. The title, section flags (Playback, Library, Account, Help) and the help for the focused row are drawn; choice dots, link chevrons and OK caps too; the missing rows are not |
| Appearance (Dark / Light) | Appearance row (Settings sheet) | partial | Under Picture; stored per device (`ViewerPrefs`, "theme"). Light covers the guide, its sheets and Channels; live chrome stays Dark, as Fire's. Libraries and the stand-by screens are still Dark. Not seen on a device |
| Screen fit (Safe / Edge) | - | to confirm | Roku scales the UI to the TV; check the developer reference on overscan and title-safe before deciding it is not needed |
| When changing channel (Stand-by card / Static) | "Changing channel" row (Settings sheet) | partial | Both choices work and are stored. Not seen on a device |
| Even out volume | - | to confirm | Needs an audio API on the `Video` node; confirm in the developer reference first |
| Libraries | Libraries row (Settings sheet) | done | Collections row is #263 (an engine port) |
| Update library | Update library row (Settings sheet) | done | |
| Hours of operation | - | missing | `HoursScreen.kt`; hours feed the scheduler, so engine drift applies (#256) |
| Family Mode, cap, PIN | Settings rows, PIN pad on the sheet | done | The Cap row and the pad name the channels a cap keeps. `app/FamilyLock.bs`, `ui/FamilyPad.bs`; back on after 2 h with no key (`KidsIdleFallback`). Forgot PIN: a server administrator approves a Quick Connect code (`app/FamilyReset.bs`); unlike Fire the approval signs in under its own device id |
| Sign out | Sign out row (Settings sheet) | done | |
| Send crash reports | - | not on Roku | No crash upload target in the Roku channel |
| User guide (QR) | User guide entry in the menu sheet (#264) | partial | The screen is Fire's (title, QR tile, scan line, address; OK or Back return). A row of the Settings sheet; its Help flag is not drawn yet |
| StationBreak Pro, Support | - | not yet | Pro tier is post-v1 (#36); Roku billing is its own work |

## Suggested order (one PR each)

1. Settings rows in the sheet: the rows that already exist (Libraries, Update library, Sign out) plus User guide. (The sheet itself is built, #291.)
2. About this channel, together with #270.
3. When changing channel: built.
4. Hours is not ported (Pro-only in Fire).

The menu sheet (#291), the Settings sheet and the User guide screen are built so far; this file is the answer to the issue's "mark any row Roku cannot support".

Changing channel: Stand-by card (default) or Static, stored per device (`ViewerPrefs`, "channelChange"). OK switches it, Left picks the stand-by card and Right the static, and the static shows for at least 500 ms (seven 80 ms frames), as Fire's does. The snow frames in `src/images/snow/` are Fire's `Snow.kt` drawn once (ink, grey noise at 28%, vignette).
