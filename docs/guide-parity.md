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

## "Starts in N min" counts the clock's minutes (item 5, B5)
**Fire** (`core/ui/.../ProgramText.kt` `minutesUntil` 133, used by the panel's `startsIn` and `minutesLeft`): both times are cut to the minute, at least 1 until the moment, 0 from then on, so a programme 30 min 30 s away, read at 10 s past the minute, says "Starts in 30 min" (rounding the seconds up would say 31).
**Roku before:** the panel's "Starts in N min" rounded the seconds up (`ceil((start - now) / 60 s)`, `GuideDetailsFor`), while the channel box already used the exact helper.
**Roku now** (`src/source/ui/GuideModel.bs`): `GuideDetailsFor` uses `GuideMinutesUntil` (Fire's rule, floor-difference of the two minutes). The hour limit and the "Starts tomorrow" wording are unchanged here (C2).

## Episode line and time ranges in Fire's words (item 5, C1 + C2)
**Fire** (`core/ui/.../ProgramText.kt`): `episodeLine` 152: "S2 E5 · Title", "S2 · Title", "E5 · Title", the title alone with neither number, nothing for a movie or an episode with no series name (strings `program_episode_*`, middle dot U+00B7). `slot` 64: "8:00 – 8:30 PM", an en dash between spaces, the meridiem on the first time only when the two halves of the day differ ("11:30 AM – 12:00 PM", "11:30 PM – 12:00 AM"), always on the second. `slotOn` 89: the weekday in front when the programme starts on another local day than now ("Tue 1:00 – 1:30 AM"). The panel's later-programme row (`feature/guide/.../ui/GuidePanel.kt` `LaterTimes`) is the slot, then "Starts in N min" at any distance; an ended programme shows the slot alone.
**Roku before:** "S2 E5 - Title" (a hyphen; nothing for a lone season or episode number, and an episode with no series name got a line), "8:00 PM - 8:30 PM", and "Starts in N min: range" under an hour, "Starts tomorrow: range" or "Starts: range" beyond, "Ended: range".
**Roku now** (`src/source/ui/GuideModel.bs`): `GuideEpisodeLine`, `GuideRangeText` (also the banner's slot), the new `GuideSlotOn`, and `GuideDetailsFor` (a later programme: slot, then "Starts in N min", counted by `GuideMinutesUntil`; an ended programme: the slot alone). A programme on now keeps its "Now: slot" until the time row is rebuilt (item D3). Not here: the slate, break and removed wording (C3), the 12/24-hour setting (B4, held).
