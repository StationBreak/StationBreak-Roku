# Spike: does a SubtitleTracks download carry the content's HttpHeaders?

Never merged, no PR into main. Branch `spike/subtitle-headers`. Synthetic only: no Jellyfin, no real token, no `.env`. The result goes into
`docs/spikes/roku-subtitle-headers.md` in a later small PR.

## What it asks
One Video node plays an 8 s synthetic HLS clip with `content.HttpHeaders = ["X-SB-Spike: 1", "Authorization: MediaBrowser Token=\"spike-not-a-token\""]`
(a fake literal). Two routes:
- `route=sidecar` (default): `content.SubtitleTracks` = one WebVTT sidecar URL (option 1/3).
- `route=hlssub`: an HLS master with an `EXT-X-MEDIA TYPE=SUBTITLES` WebVTT rendition (option 4).

The server (`server.js`) notes only, per request: the kind (`master`, `segment`, `sidecar-vtt`, `hls-master`, `hls-variant`, `hls-segment`,
`hls-sub-playlist`, `hls-sub-segment`), the path, and whether `X-SB-Spike` and `Authorization` arrived (yes/no). Never a value, never an address.
`GET /__summary` prints the counts per kind.

## Steps (on the test machine)
1. `./make-media.sh` (needs ffmpeg) makes the clip under `media/`.
2. `HOST=0.0.0.0 PORT=8099 node server.js` (HOST defaults to loopback; 0.0.0.0 lets the Roku reach it; stop it when done).
3. `SPIKE_BASE=http://<this-machine's-LAN-address>:8099 python3 build.py` writes `out/spike.zip` (the address is only in the zip).
4. Sideload `out/spike.zip` (the testing session does this, with the owner's go), turn the system caption setting ON, launch the channel,
   let it play to the end; then relaunch with launch arg `route=hlssub` and do it again.
5. `curl http://127.0.0.1:8099/__summary` and take a screenshot of each route while it plays.
6. Stop the server, restore the release build on the Roku, delete `out/` and `media/` (both are git-ignored).

## Report
For each kind of request: whether `X-SB-Spike` and `Authorization` arrived; whether captions rendered (screenshot) on each route.
