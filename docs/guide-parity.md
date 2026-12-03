# Roku item 5: guide parity with Fire

Fire (`stationbreaktv` at `REFERENCE_COMMIT`) is the source of truth; this file records each guide change made for parity, with the Fire and Roku places. The gap list and its order are in the item 5 issue.

## Menu opens on Channels, never on Exit
**Fire** (`feature/guide/.../GuideViewModel.kt`: `back()` opens the menu sheet on `GuideMenuEntry.Channels`; with no grid and no libraries `toSettings()` opens it on Settings, where the libraries are chosen again; Select on Exit, and Back in a sheet that Back opened, leave live TV).
**Roku before:** a menu state with no `menuItem` field (every fresh menu: Back from the playing cell, the empty guide) was on EXIT, so one OK there left the app (found from the Update library exit: `GuideMenuItem`, `GuideBackAction` -> toMenu, `openEmptyGuide`).
**Roku now** (`src/source/ui/GuideModel.bs`): Back opens the row on Channels, on Libraries with no grid (Fire's Settings); a state without the field reads as Channels; Back on the row and OK on the Exit entry still leave, as Fire does. Tests: `tests/guidemodel.test.brs` (the landing entry, OK there never exits, the empty guide opens on Libraries, OK on Exit exits).

## "Starts in N min" counts the clock's minutes (item 5, B5)
**Fire** (`core/ui/.../ProgramText.kt` `minutesUntil` 133, used by the panel's `startsIn` and `minutesLeft`): both times are cut to the minute, at least 1 until the moment, 0 from then on, so a programme 30 min 30 s away, read at 10 s past the minute, says "Starts in 30 min" (rounding the seconds up would say 31).
**Roku before:** the panel's "Starts in N min" rounded the seconds up (`ceil((start - now) / 60 s)`, `GuideDetailsFor`), while the channel box already used the exact helper.
**Roku now** (`src/source/ui/GuideModel.bs`): `GuideDetailsFor` uses `GuideMinutesUntil` (Fire's rule, floor-difference of the two minutes). The hour limit and the "Starts tomorrow" wording are unchanged here (C2).
