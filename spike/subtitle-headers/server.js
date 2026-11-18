#!/usr/bin/env node
// Spike server (never merged): serves a synthetic HLS clip, a WebVTT sidecar and an HLS subtitle rendition, and notes for each request
// ONLY: the kind of request, its path, and whether X-SB-Spike and Authorization arrived (yes/no). Never a header value, never an address.
// Binds to 127.0.0.1 unless HOST is set (HOST=0.0.0.0 to let the Roku reach it). Run make-media.sh first.
const http = require("http");
const fs = require("fs");
const path = require("path");

const root = path.join(__dirname, "media", "clip");
const host = process.env.HOST || "127.0.0.1";
const port = Number(process.env.PORT || 8099);
const counts = {};

const sidecarVtt = "WEBVTT\n\n00:00:00.500 --> 00:00:07.500\nSpike caption (sidecar)\n";
const segmentVtt = "WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:900000,LOCAL:00:00:00.000\n\n00:00:00.500 --> 00:00:07.500\nSpike caption (HLS rendition)\n";
const hlsMaster = [
  "#EXTM3U",
  '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="subs",NAME="English",LANGUAGE="eng",DEFAULT=YES,AUTOSELECT=YES,URI="sub/eng.m3u8"',
  '#EXT-X-STREAM-INF:BANDWIDTH=900000,RESOLUTION=640x360,CODECS="avc1.4d001f,mp4a.40.2",SUBTITLES="subs"',
  "v/index.m3u8",
  "",
].join("\n");
const subPlaylist = ["#EXTM3U", "#EXT-X-VERSION:3", "#EXT-X-TARGETDURATION:8", "#EXT-X-MEDIA-SEQUENCE:0", "#EXT-X-PLAYLIST-TYPE:VOD", "#EXTINF:8.0,", "eng.vtt", "#EXT-X-ENDLIST", ""].join("\n");

// The only paths served: { kind, type, body } by exact path, or a segment pattern.
const fixed = {
  "/sidecar/index.m3u8": { kind: "master", type: "application/vnd.apple.mpegurl", file: "index.m3u8" },
  "/sidecar/sub.vtt": { kind: "sidecar-vtt", type: "text/vtt", body: sidecarVtt },
  "/hlssub/master.m3u8": { kind: "hls-master", type: "application/vnd.apple.mpegurl", body: hlsMaster },
  "/hlssub/v/index.m3u8": { kind: "hls-variant", type: "application/vnd.apple.mpegurl", file: "index.m3u8" },
  "/hlssub/sub/eng.m3u8": { kind: "hls-sub-playlist", type: "application/vnd.apple.mpegurl", body: subPlaylist },
  "/hlssub/sub/eng.vtt": { kind: "hls-sub-segment", type: "text/vtt", body: segmentVtt },
};
function route(p) {
  if (fixed[p]) return fixed[p];
  let m = /^\/sidecar\/(seg\d{1,3}\.ts)$/.exec(p);
  if (m) return { kind: "segment", type: "video/mp2t", file: m[1] };
  m = /^\/hlssub\/v\/(seg\d{1,3}\.ts)$/.exec(p);
  if (m) return { kind: "hls-segment", type: "video/mp2t", file: m[1] };
  return null;
}

http
  .createServer((req, res) => {
    const p = (req.url || "").split("?")[0];
    if (p === "/__summary") {
      res.writeHead(200, { "Content-Type": "application/json" });
      return res.end(JSON.stringify(counts, null, 2) + "\n");
    }
    const hit = req.method === "GET" || req.method === "HEAD" ? route(p) : null;
    if (!hit) {
      res.writeHead(404);
      return res.end();
    }
    const spike = req.headers["x-sb-spike"] !== undefined;
    const auth = req.headers["authorization"] !== undefined;
    const c = (counts[hit.kind] = counts[hit.kind] || { requests: 0, withSpikeHeader: 0, withAuthorization: 0 });
    c.requests += 1;
    if (spike) c.withSpikeHeader += 1;
    if (auth) c.withAuthorization += 1;
    console.log(JSON.stringify({ kind: hit.kind, path: p, spikeHeader: spike ? "yes" : "no", authorization: auth ? "yes" : "no" }));
    const data = hit.body !== undefined ? Buffer.from(hit.body) : fs.readFileSync(path.join(root, hit.file));
    res.writeHead(200, { "Content-Type": hit.type, "Content-Length": data.length, "Cache-Control": "no-store" });
    res.end(req.method === "HEAD" ? undefined : data);
  })
  .listen(port, host, () => console.log(JSON.stringify({ listening: true, host, port })));
