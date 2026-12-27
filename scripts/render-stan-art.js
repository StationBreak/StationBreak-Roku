// Renders Fire's station-screen art (art/brand/screen-*.svg in StationBreak/stationbreaktv) into the images the channel ships (#261).
//   node scripts/render-stan-art.js <path to a stationbreaktv checkout>
// The art is rendered WITHOUT its copy: the headline, the status, the detail, the sign-off and the clock are drawn by the channel (Labels) so they can change. Stan, with
// the glyphs around him, goes into <screen>-stan.png (820x890 at 150, 0) so the channel can move him. Output: src/images/stan/<screen>_fhd.png (1920x1080) and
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

// The off-air sleeper's Zs drift up, so the channel draws them too (StanArt).
function withoutZs(svg) {
  return svg.replace(/<text\b[^>]*>Z<\/text>/g, "");
}

// The off-air stars twinkle, so they come out too: five four-point stars at Fire's places (StanScenes.kt STARS).
function withoutStars(svg) {
  return svg.replace(
    /<path d="M(1420 136|1790 320|1180 221|300 169|880 122) [^>]*\/>/g,
    "",
  );
}

// The sparks twinkle and the smoke rises off a Stan in trouble, so the channel draws them too (StanArt): the four stars around him and the three fading puffs.
function withoutSparks(svg) {
  return svg
    .replace(/<path d="M(-196 -172|196 -126|150 -220|-150 108) [^>]*\/>/g, "")
    .replace(/<circle\b[^>]*fill="#CFCBC2" opacity="[^"]*"[^>]*\/>/g, "");
}

// The standby blocks count up, so the channel draws them (StanArt): the seven 30 x 30 squares come out of the picture.
function withoutBlocks(svg) {
  return svg.replace(/<rect\b[^>]*\bwidth="30" height="30"[^>]*\/>/g, "");
}

// Stan moves, so each screen's Stan comes out of its picture into one of his own (StanArt): the group placed at (560, y) (no group follows it).
const figureAt = /<g transform="translate\(560 \d+\)[\s\S]*<\/g>/;
const figureBox = { x: 150, y: 0, width: 820, height: 890 };

async function renderFigure(browser, css, art, file) {
  const page = await browser.newPage({
    viewport: { width: 1920, height: 1080 },
  });
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1920 1080" width="1920" height="1080">${figureAt.exec(art)[0]}</svg>`;
  await page.setContent(
    `<style>${css}body{margin:0}svg{display:block}</style>${svg}`,
  );
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: file, clip: figureBox, omitBackground: true });
  await page.close();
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
    const art = withoutBlocks(
      withoutCopy(
        fs.readFileSync(
          path.join(fire, "art", "brand", `screen-${screen}.svg`),
          "utf-8",
        ),
      ),
    );
    const whole =
      screen === "off-air"
        ? withoutStars(withoutZs(art))
        : screen === "difficulties"
          ? withoutSparks(art)
          : art;
    await renderFigure(
      browser,
      css,
      whole,
      path.join(out, `${screen}-stan.png`),
    );
    const svg = whole.replace(figureAt, "");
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
  // One standby block, filled and empty, as the study draws it: a 30 square with a 3 stroke in the detail's grey.
  for (const [name, fill] of [
    ["block-on", "#E8642C"],
    ["block-off", "none"],
  ]) {
    const page = await browser.newPage({
      viewport: { width: 33, height: 33 },
    });
    await page.setContent(
      `<style>body{margin:0}svg{display:block}</style><svg width="33" height="33"><rect x="1.5" y="1.5" width="30" height="30" fill="${fill}" stroke="#CFCBC2" stroke-width="3"/></svg>`,
    );
    await page.screenshot({
      path: path.join(out, `${name}.png`),
      omitBackground: true,
    });
    await page.close();
  }
  // One Z at the drift's largest size (84 of Stan's units, 1.72 times), its baseline 110 px down, shrunk as it is drawn.
  {
    const page = await browser.newPage({
      viewport: { width: 96, height: 117 },
    });
    await page.setContent(
      `<style>${css}body{margin:0}svg{display:block}</style><svg width="96" height="117" viewBox="0 -64 56 68"><text x="0" y="0" font-family="Ranchers" font-size="84" fill="#E8642C">Z</text></svg>`,
    );
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({
      path: path.join(out, "z.png"),
      omitBackground: true,
    });
    await page.close();
  }
  // One star, at twice the largest one's size, drawn smaller where it is placed.
  {
    const page = await browser.newPage({ viewport: { width: 56, height: 56 } });
    await page.setContent(
      `<style>body{margin:0}svg{display:block}</style><svg width="56" height="56" viewBox="-14 -14 28 28"><path d="M0 -14 L3.92 -3.92 L14 0 L3.92 3.92 L0 14 L-3.92 3.92 L-14 0 L-3.92 -3.92 Z" fill="#F3EEE3"/></svg>`,
    );
    await page.screenshot({
      path: path.join(out, "star.png"),
      omitBackground: true,
    });
    await page.close();
  }
  // One spark at twice the largest one's size, and one puff of smoke at its widest.
  for (const [name, size, box, shape] of [
    [
      "spark",
      88,
      "-25 -25 50 50",
      '<path d="M0 -25 L7 -7 L25 0 L7 7 L0 25 L-7 7 L-25 0 L-7 -7 Z" fill="#E8642C"/>',
    ],
    ["puff", 104, "-30 -30 60 60", '<circle r="30" fill="#CFCBC2"/>'],
  ]) {
    const page = await browser.newPage({
      viewport: { width: size, height: size },
    });
    await page.setContent(
      `<style>body{margin:0}svg{display:block}</style><svg width="${size}" height="${size}" viewBox="${box}">${shape}</svg>`,
    );
    await page.screenshot({
      path: path.join(out, `${name}.png`),
      omitBackground: true,
    });
    await page.close();
  }
  await browser.close();
})();
