// Renders Fire's station-screen art (art/brand/screen-*.svg in StationBreak/stationbreaktv) into the images the channel ships (#261).
//   node scripts/render-stan-art.js <path to a stationbreaktv checkout>
// The art is rendered WITHOUT its copy: the headline, the status, the detail, the sign-off and the clock are drawn by the channel (Labels) so they can change; Stan, the
// decoration and the glyphs that are part of the art (the sleeper's Zs, the shrug's question mark) stay. Output: src/images/stan/<screen>_fhd.png (1920x1080) and
// <screen>_hd.png (1280x720), reduced to 64 colours with ImageMagick (`convert`): the soft ground and its dots are about 1.8 MB a screen as true colour, about 0.15 MB reduced, and the art is flat colour on a dark gradient.
// Needs Playwright with Chromium and ImageMagick (neither is a dependency of this repo; they only make the images that are committed).
const fs = require("fs");
const { execFileSync } = require("child_process");
const path = require("path");
const { chromium } = require("playwright");

const root = path.join(__dirname, "..");
const fire = process.argv[2];
if (!fire) {
  console.error(
    "usage: node scripts/render-stan-art.js <stationbreaktv checkout>",
  );
  process.exit(2);
}
const screens = ["tuning", "off-air", "no-signal", "difficulties"];
const sizes = { fhd: [1920, 1080], hd: [1280, 720] };
const fonts = [
  ["Ranchers", "normal", "Ranchers-Regular.ttf"],
  ["Space Mono", "bold", "SpaceMono-Bold.ttf"],
];

// The channel's own copy: a text of the screen at a positive baseline in the stage (the sleeper's Zs and the shrug's question mark sit at negative y inside the art's groups).
function withoutCopy(svg) {
  return svg.replace(/<text\b([^>]*)>[^<]*<\/text>/g, (whole, attrs) => {
    const y = /\by="(-?[\d.]+)"/.exec(attrs);
    return y && Number(y[1]) < 0 ? whole : "";
  });
}

(async () => {
  const browser = await chromium.launch();
  const out = path.join(root, "src", "images", "stan");
  fs.mkdirSync(out, { recursive: true });
  const css = fonts
    .map(
      ([family, weight, file]) =>
        `@font-face{font-family:"${family}";font-weight:${weight};src:url("data:font/ttf;base64,${fs.readFileSync(path.join(root, "src", "fonts", file)).toString("base64")}")}`,
    )
    .join("");
  for (const screen of screens) {
    const svg = withoutCopy(
      fs.readFileSync(
        path.join(fire, "art", "brand", `screen-${screen}.svg`),
        "utf-8",
      ),
    );
    for (const [name, [w, h]] of Object.entries(sizes)) {
      const page = await browser.newPage({ viewport: { width: w, height: h } });
      await page.setContent(
        `<style>${css}html,body{margin:0;background:#000}svg{display:block;width:${w}px;height:${h}px}</style>${svg}`,
      );
      await page.evaluate(() => document.fonts.ready);
      const file = path.join(out, `${screen}_${name}.png`);
      await page.screenshot({ path: file });
      execFileSync("convert", [
        file,
        "-colors",
        "64",
        "-strip",
        "-define",
        "png:compression-level=9",
        file,
      ]);
      await page.close();
    }
  }
  await browser.close();
})();
