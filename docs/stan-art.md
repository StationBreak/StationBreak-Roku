# Stan and the station screens: the art (#261)

Fire draws Stan and four station screens (tuning, off-air, no-signal, difficulties) from `art/brand/stan-*.svg` and `art/brand/screen-*.svg` in `StationBreak/stationbreaktv` (checked at `ed877699`). Roku's Poster takes PNG, JPEG and WebP, not SVG (Roku reference, Poster node), so the screens are rendered to images here.

`node scripts/render-stan-art.js <stationbreaktv checkout>` makes `src/images/stan/<screen>_fhd.png` (1920x1080) and `<screen>_hd.png` (1280x720). Needs Playwright with Chromium and ImageMagick; neither is a repo dependency, they only produce the committed images.

`scripts/render-art.sh` (rsvg-convert and ImageMagick; these need no copy removed, so no browser) makes the setup screens' Stan and speech bubble in `src/images/art/`.

## Calls made
- The channel draws the copy, not the image: the headline, status, detail, sign-off and clock are removed from the art (they are live text in Fire too), so the words can change. What stays is Stan, the ground, the wave rule, and the glyphs that are art (the sleeper's Zs, the shrug's question mark).
- Fonts are the channel's own Ranchers and Space Mono (`src/fonts`), embedded while rendering, so the glyphs match.
- Dark ground only; Roku has no light mode. The `-light` screen SVGs are not rendered: no Roku screen uses them yet. The four moods the setup screens show, and the sleeping one without its teddy bear, are rendered.
- Reduced to 64 colours with ImageMagick: true colour is about 1.8 MB a screen (the dotted ground does not compress), reduced about 0.17 MB (FHD) and 0.08 MB (HD). Eight files, about 1 MB.
- Fire animates Stan; these are still frames.
- Shown by the live screen (`StanArt` Poster + Labels, words and layout in `ui/StanScreens.bs`): the tuning wait ("One moment"), off air, technical difficulties and the playback problem card, and the two "no channels" rest cards. The FHD picture is used at every size. Copy is Fire's `live_stan_*` strings; the Label has no letter spacing and the detail is Muted (Fire's grey is not a brand token here); `StanArt` draws Fire's sign-off and clock at the full picture, and counts the standby blocks up on the tuning picture; the rest of Fire's animation is not drawn. In the guide's corner window the art shows without words.
- Not wired yet: the loading screen ("BUILDING YOUR CHANNELS", its bar and count sit on the card), the no-libraries screen, and the station-break and hold lines. The first sync (LiveScene's sync screen) shows him from the start of an account's first sync (`FirstSyncDone`), and otherwise once a load is reading the server. The setup screens (welcome, server, signed in, libraries) show Stan with Fire's line (`StanArtHost`, `ui/StanHostCopy.bs`); of his animation the blink (a second picture of the awake eyes shut, `StanArtHost`), the talking mouth (pictures with an O, 1.2 s on a new line), a sleeper's breathing and drifting Zs (`stan-z.png`), the bob, the hop and the cheer's bounce are drawn (`StanMotion`), not ears. After 60 s with no key and no new cue he shows asleep, unless busy.
