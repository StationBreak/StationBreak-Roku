# Roku item 5: guide parity with Fire

Fire (`stationbreaktv` at `REFERENCE_COMMIT`) is the source of truth; this file records each guide change made for parity, with the Fire and Roku places. The gap list and its order are in the item 5 issue.

## Menu opens on Channels, never on Exit
**Fire** (`feature/guide/.../GuideViewModel.kt`: `back()` opens the menu sheet on `GuideMenuEntry.Channels`; with no grid and no libraries `toSettings()` opens it on Settings, where the libraries are chosen again; Select on Exit, and Back in a sheet that Back opened, leave live TV).
**Roku before:** a menu state with no `menuItem` field (every fresh menu: Back from the playing cell, the empty guide) was on EXIT, so one OK there left the app (found from the Update library exit: `GuideMenuItem`, `GuideBackAction` -> toMenu, `openEmptyGuide`).
**Roku now** (`src/source/ui/GuideModel.bs`): Back opens the row on Channels, on Libraries with no grid (Fire's Settings); a state without the field reads as Channels; Back on the row and OK on the Exit entry still leave, as Fire does. Tests: `tests/guidemodel.test.brs` (the landing entry, OK there never exits, the empty guide opens on Libraries, OK on Exit exits).

## Select on a programme tunes its channel (item 5, A2)
**Fire** (`feature/guide/.../GuideViewModel.kt` `select()` 462, `selectCell` 488; hint kinds `ui/GuideScreen.kt` `hintKindOf` 400): OK on a cell on air now tunes its channel (a slate too); on a programme that has not begun, or has ended but is still on the grid, it also tunes (the channel plays what is on now; the hint says "Watch channel"); a later slate, break or unavailable cell has nothing to watch and OK does nothing (no hint).
**Roku before:** OK tuned only a programme on air now; nothing on a later programme or a slate on air (`GuideStateKey` OK branch, `GuideHints`).
**Roku now** (`src/source/ui/GuideModel.bs`): one pure rule, `GuideOkKind(cell, nowMs)` ("watch" / "watchChannel" / "none"), drives both the key and the hint ("OK  Watch", "OK  Watch channel", none). Reverses the earlier test "OK on a slate cell does nothing, even when it is on air". OK on the channel column still tunes (Fire opens "About this channel": held for Phil, item A3).
