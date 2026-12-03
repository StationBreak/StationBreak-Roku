# Roku item 5: guide parity with Fire

Fire (`stationbreaktv` at `REFERENCE_COMMIT`) is the source of truth; this file records each guide change made for parity, with the Fire and Roku places. The gap list and its order are in the item 5 issue.

## Menu opens on Channels, never on Exit
**Fire** (`feature/guide/.../GuideViewModel.kt`: `back()` opens the menu sheet on `GuideMenuEntry.Channels`; with no grid and no libraries `toSettings()` opens it on Settings, where the libraries are chosen again; Select on Exit, and Back in a sheet that Back opened, leave live TV).
**Roku before:** a menu state with no `menuItem` field (every fresh menu: Back from the playing cell, the empty guide) was on EXIT, so one OK there left the app (found from the Update library exit: `GuideMenuItem`, `GuideBackAction` -> toMenu, `openEmptyGuide`).
**Roku now** (`src/source/ui/GuideModel.bs`): Back opens the row on Channels, on Libraries with no grid (Fire's Settings); a state without the field reads as Channels; Back on the row and OK on the Exit entry still leave, as Fire does. Tests: `tests/guidemodel.test.brs` (the landing entry, OK there never exits, the empty guide opens on Libraries, OK on Exit exits).

## Slate, break and removed wording; the empty guide (item 5, C3 + C4)
**Fire** (`feature/guide/.../ui/GuideText.kt` `cellTitle` 31, `CellLabels.kt`, strings): a slate is "Off the air" (its plate on the grid is the capitals, "OFF THE AIR"; the panel says "Off the air until 8:30 PM" and, in the time row, its slot with the minutes left or how soon it starts), a station break is "Station break" (its meta line says what is up next, already matched), a programme whose item left the library is "Removed", and an empty guide says "Nothing on the guide yet" (`guide_empty`).
**Roku before:** "Off air" / "Off air until ..." / "Unavailable" / "Nothing is on right now.".
**Roku now** (`src/source/ui/GuideModel.bs`, `src/components/GuideOverlay.bs`): `GuideOffAirText`, `GuideRemovedText`, `GuideEmptyText` hold the words (one place), used by the cell plate, the On now / Next line, the details panel and the banner's title; a slate's panel title is "Off the air until <end>" and its time line is the slot then "N min left" or "Starts in N min". **Not here:** `guide_no_libraries` ("None of this TV's libraries are available. Choose them in Settings, Libraries.") needs the guide to know why it is empty (Roku opens the empty guide for a refused lineup without the reason), and the loading text belongs to the stand-by screens (E2, held); the live banner's "Off air" line (LiveScene) is item E1.
