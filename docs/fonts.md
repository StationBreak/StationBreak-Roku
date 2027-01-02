# Fonts

The channel draws its text in the Fire TV app's faces (issue #260; the colours are in `src/source/ui/BrandColors.bs`). The TrueType files in `src/fonts/` are Fire's own, byte for byte, from the reference's `core/ui/src/main/res/font/`; `docs/fonts.sha256` lists them with their licence texts (`sha256sum` format, paths from the repo root). Test section "6t brand fonts" fails when a file stops matching its hash, is not Fire's, is missing or extra (also in the STAGED package), when a component uses a system font, or when a `<Font>` in `src/components` is not one of the roles below (or of `SetFonts.bs`).

## The faces

| Face | Files here (Fire's name) | Used for |
| --- | --- | --- |
| Manrope | `Manrope-Regular/Medium/SemiBold/Bold.ttf` (`manrope_regular/medium/semibold/bold.ttf`) | everything that is read: titles, lines, times, numbers (Fire's `GuideType.Proportional`) |
| Space Mono Bold | `SpaceMono-Bold.ttf` (`space_mono_bold.ttf`) | the teletype flag: NOW and the Channels screen's group headings (Fire's `BroadcastType.Mono`, DESIGN.md "Flag") |
| Ranchers | `Ranchers-Regular.ttf` (`ranchers_regular.ttf`) | the wordmark on the sign-in screen, the stand-by headlines and Stan's speech (Fire's `BroadcastType.Voice`, DESIGN.md "Name") |

Only the weights the channel draws are copied: Fire's four Manrope weights are all used. Nothing is converted or subset (a Roku `Font` takes a TrueType file as it is).

## Provenance and licence

Every face is SIL Open Font License 1.1, as in Fire (`core/ui/FONTS.md` there has the upstream repositories and commits: Manrope googlefonts/manrope `6f81ebecdf65e4463b798cc07b16a4f8d5216917`; Space Mono google/fonts `e7db6ca603fd4862010383ff17ffd6cc4ffac1c0`; Ranchers google/fonts `90abd17b4f97671435798b6147b698aa9087612f`). The licence texts ship with the fonts, in the package: `src/fonts/OFL-Manrope.txt`, `OFL-SpaceMono.txt`, `OFL-Ranchers.txt`, the same bytes as Fire's `core/ui/src/main/assets/licenses/`. `NOTICE` names every font; "The set" below has Jost and Plus Jakarta Sans. Fonts load only from the package (`pkg:/fonts/`), never from the server or the network.

## The type scale

`src/source/ui/BrandFonts.bs` holds one entry per role: the file and the size in points at 1920 x 1080. A Fire size in sp is the size in dp (density 1 on the 960 x 540 dp screen), and a 1080p TV is 2x that, so the point size is **2 x Fire's sp**; nothing is under 20 (Fire's ten-foot floor, DESIGN.md: nothing under 10 sp). Components write the same values as a `<Font role="font" uri="pkg:/fonts/..." size="..." />` child (XML cannot call a function); code that builds labels asks `BrandFontNode(role)` (`source/platform/FontNode.bs`).

| Role | Face | pt | Fire | Used by |
| --- | --- | --- | --- | --- |
| wordmark | Ranchers | 72 | DESIGN.md "Name" (no size; under the 40 sp screen headline, fits the 96 px line) | sign-in title |
| title | Manrope SemiBold | 48 | headline 24 sp (`ProgramInfoOverlay`) | screen titles, guide panel and info panel title, the card title, the number picker's digits |
| heading | Manrope Bold | 36 | `CableBanner` TitleSize 18 sp Bold | banner title, the card title in the guide's corner window |
| body | Manrope Medium | 32 | sheet body 16 sp (`SheetMeasures.BodySize`) | setup and status lines, Channels rows, dialog text |
| caption | Manrope Regular | 28 | sheet caption 14 sp | notices, the sync count, the picker's hint |
| itemTitle | Manrope Medium | 26 | title 13 sp (`GuideCells` TITLE_SP) | programme names in the grid, episode lines, the banner's name and range |
| overview | Manrope Regular | 26 | 13 sp (`ProgramInfoOverlay` overview) | the overview |
| detail | Manrope Regular | 22 | body 11 sp | second lines, times, hints, the guide's channel line |
| tag | Manrope SemiBold | 20 | 10 sp SemiBold (PanelTagRow.kt) | the rating tag and channel box tags in the guide panel |
| label | Manrope Medium | 22 | label 11 sp (tabular) | channel numbers and the clock in the guide, the menu chips |
| pictureLabel | Manrope SemiBold | 22 | `PictureLabelBar` LabelSize 11 sp | the number and title on the guide's picture |
| bannerNumber | Manrope SemiBold | 40 | `CableBanner` FlipNumberSize 20 sp | the large number on the sign-in screen |
| strip | Manrope Medium | 24 | `TransportStrip` 12 sp | the transport line |
| initials | Manrope Bold | 24 | `ChannelMark` 12 sp Bold | a mark's initials |
| flag | Space Mono Bold | 20 | flag 10 sp | NOW, the Channels screen's group headings |
| stanHeadline | Ranchers | 156 | stand-by screen headline (`art/brand/screen-*.svg`) | the stand-by screens' headline (#261) |
| stanStatus | Space Mono Bold | 32 | the same SVGs | the stand-by screens' status line |
| stanDetail | Space Mono Bold | 28 | the same SVGs | the stand-by screens' detail line |
| stationBug | Ranchers | 26 | `GuideStationBug.kt` `BugTextSize` 13 sp | the wordmark beside Stan's head in the guide |
| stanBubble | Ranchers | 44 | `StanBubble` 22 sp (`StanHost.kt`) | what Stan says on the setup screens |
| quickConnectCode | Space Mono Bold | 144 | `SignInPanels` CodeSize 72 sp | the Quick Connect code |

## What differs from Fire, and why

- **Tabular figures.** Fire sets the OpenType `tnum` feature on times and numbers (`guideFigures`). A Roku `Font` node has no feature setting, so times and numbers use Manrope's default figures. Times sit in boxes aligned left, centre or right, as before.
- **Letter spacing.** Fire tracks the flag at 0.13 em. A Roku `Label` has no letter spacing; the flag is Space Mono Bold, capitals, untracked.
- **Line height.** A Roku label takes its line height from the font; Fire sets 1.2x on prose. The overview window (`InfoPanel`) still counts lines from `boundingRect`.
- **Not mirrored:** Fire's screen body (20 sp, setup messages) is 40 points; the Roku setup lines stay at `body` (32), the size they had room for.

## The set

Fire's redesign "The set" (SPEC 2.2; `src/source/ui/SetFonts.bs`, colours in `SetColors.bs`) adds Jost (Bold, ExtraBold) and Plus Jakarta Sans (Medium, SemiBold, Bold, ExtraBold), used beside the faces above while screens move over. The files and OFL texts are Fire's at cf592f27 (`core/ui/src/main/res/font/`), which cut them as static instances from google/fonts `e7db6ca603fd4862010383ff17ffd6cc4ffac1c0`; `core/ui/FONTS.md` there has the method. Only the weights a role uses are copied.

## Updating

Copy the new files from the reference, regenerate the manifest (`sha256sum src/fonts/* | LC_ALL=C sort -k2 > docs/fonts.sha256`), and change the count in the test if a file is added.
