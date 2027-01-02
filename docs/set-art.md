# The set: images

Fire's redesign "The set" (stationbreaktv `docs/design/the-set-r8/`, cf592f27) draws moulded picture tubes, a backdrop, wordmarks and Stan's jade bezel. Roku has no path clip and no SVG, so they are rendered ahead: `scripts/render-set-art.sh <stationbreaktv checkout>` writes `src/images/set/`. Each is drawn at its own size; only the key cap is a 9-patch.

| File | Size | Where it goes at 1920 x 1080 | Texture |
| --- | --- | --- | --- |
| `slate-night.jpg`, `slate-day.jpg` | 1920 x 1080 | the whole screen: chassis, Jade glow backdrop and slate tube in one | 8.3 MB |
| `slate-setup-night.jpg` | 1920 x 1080 | the same with the setup screens' dark wash | 8.3 MB |
| `tube-guide-night.png`, `tube-guide-day.png` | 798 x 528 | over the guide's video, 56 px outside the tube's 686 x 416 box | 1.7 MB |
| `wordmark-{night,day}.png` | 235 x 60 | sign-off row | under 0.1 MB |
| `wordmark-footer-{night,day}.png` | 157 x 40 | guide footer | under 0.1 MB |
| `wordmark-stacked-{night,day}.png` | 272 x 160 | splash and first sync | 0.2 MB |
| `key-cap.9.png` | 38 x 38 (9-patch) | a key hint's cap, stretched to the key's name (`SetKeyHint`) | under 0.1 MB |
| `stan-bezel.png` | 124 x 121 | at 130, 174 inside a 440 x 381 setup Stan picture | under 0.1 MB |

Texture memory is width x height x 4, whatever the file's size, so a screen loads one slate and drops it when it leaves.

## Shared components

- `SetSlate`: a full screen's ground and sign-off row.
- `SetKeyHint`: a remote key on its cap, with what it does.

## Calls made

- A full-screen slate is one picture (chassis, backdrop and tube), not the three layers Fire composites: less texture memory, and no clip is needed. Content is drawn over the glass sheen, not under it.
- The slates are JPEG (quality 92): opaque, and about a sixth of the PNG's size.
- Default backdrop only (B1); there is no backdrop setting.
- The guide tube is Fire's full frame, not its bezel and glass pair: over a video the two together are the same picture.
- Only Stan's bold bezel (under 360 px tall). The thin one comes with the screens that size him.
