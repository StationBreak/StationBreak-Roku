// Renders Fire's user guide QR code (feature/guide/src/main/res/drawable/guide_user_guide_qr.xml, a 37x37 vector made by Fire's
// GuideQrTest from https://stationbreak.tv/guide/) to src/images/guide/user-guide-qr.png, 8 pixels a module, in the same cream tile
// with ink modules (never inverted: many phone cameras cannot read an inverted code).
// Usage: node scripts/render-user-guide-qr.js <path to Fire's guide_user_guide_qr.xml>
"use strict";
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const SCALE = 8;
const source = fs.readFileSync(process.argv[2] || "", "utf8");
const size = Number(/android:viewportWidth="(\d+)"/.exec(source)[1]);
const dark = /#FF([0-9A-F]{6})" android:pathData="(M4,4[^"]*)"/.exec(source);
if (!dark) throw new Error("the module path was not found");
const modules = Array.from({ length: size }, () => new Uint8Array(size));
for (const m of dark[2].matchAll(/M(\d+),(\d+)h(\d+)v(\d+)h-\d+z/g)) {
  const [x, y, w, h] = m.slice(1).map(Number);
  for (let j = y; j < y + h; j++)
    for (let i = x; i < x + w; i++) modules[j][i] = 1;
}
const px = size * SCALE;
const cream = [0xf3, 0xee, 0xe3];
const ink = [0x1c, 0x1b, 0x19];
const raw = Buffer.alloc((px * 3 + 1) * px);
for (let y = 0; y < px; y++) {
  raw[y * (px * 3 + 1)] = 0;
  for (let x = 0; x < px; x++) {
    const c = modules[Math.floor(y / SCALE)][Math.floor(x / SCALE)]
      ? ink
      : cream;
    raw.set(c, y * (px * 3 + 1) + 1 + x * 3);
  }
}
const crcTable = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
const crc = (buf) => {
  let c = 0xffffffff;
  for (const b of buf) c = crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
};
const chunk = (type, data) => {
  const body = Buffer.concat([Buffer.from(type), data]);
  const out = Buffer.alloc(body.length + 8);
  out.writeUInt32BE(data.length, 0);
  body.copy(out, 4);
  out.writeUInt32BE(crc(body), body.length + 4);
  return out;
};
const head = Buffer.alloc(13);
head.writeUInt32BE(px, 0);
head.writeUInt32BE(px, 4);
head[8] = 8;
head[9] = 2;
const png = Buffer.concat([
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
  chunk("IHDR", head),
  chunk("IDAT", zlib.deflateSync(raw)),
  chunk("IEND", Buffer.alloc(0)),
]);
fs.writeFileSync(
  path.join(__dirname, "..", "src", "images", "guide", "user-guide-qr.png"),
  png,
);
console.log(`wrote ${px}x${px}`);
