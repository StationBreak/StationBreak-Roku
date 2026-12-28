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

// The question mark over a Stan with no signal bobs, so the channel draws it (StanArt).
function withoutQuestion(svg) {
  return svg.replace(/<text\b[^>]*>\?<\/text>/g, "");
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

// A Stan in trouble flails and kicks, so his arms and his kicking leg come out of the picture and the channel draws them (StanArt).
function withoutLimbs(svg) {
  const made = svg
    .replace(/<path d="M(-116 0|116 10) Q[^>]*\/>\s*<circle [^>]*\/>/g, "")
    .replace(/<path d="M55 86 [^>]*\/>\s*<rect [^>]*\/>/, "");
  if (made.includes("M-116 0 Q") || made.includes("M55 86 ")) {
    throw new Error("Fire's art changed: the limbs were not found");
  }
  return made;
}

// Each limb at three points of its swing (StanShapes.kt Arms.Flail and Legs.Kick: the hands 8 units up and down, the leg 8 degrees either way of 43). `at` is where its picture lies
// in his own (at 150, 0); StanArt places it there.
function limbs() {
  const stroke = (d) =>
    `<path d="${d}" fill="none" stroke="#F3EEE3" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>`;
  const hand = (x, y) => `<circle cx="${x}" cy="${y}" r="12" fill="#F3EEE3"/>`;
  return [-1, 0, 1].flatMap((k, i) => {
    const b = 8 * k;
    const kick = 43 + 8 * k;
    const a = (kick * Math.PI) / 180;
    const x = +(55 + 63 * Math.sin(a)).toFixed(1);
    const y = +(86 + 63 * Math.cos(a)).toFixed(1);
    return [
      {
        name: `flail-left${i}`,
        at: [79, 414, 149, 221],
        art: stroke(`M-116 0 Q-170 -30 -160 ${-82 + b}`) + hand(-160, -86 + b),
      },
      {
        name: `flail-right${i}`,
        at: [588, 494, 166, 139],
        art: stroke(`M116 10 Q160 44 178 ${2 - b}`) + hand(179, -2 - b),
      },
      {
        name: `kick${i}`,
        at: [504, 679, 220, 196],
        art:
          stroke(`M55 86 L${x} ${y}`) +
          `<rect x="${x - 14}" y="${y - 6}" width="46" height="20" rx="10" fill="#E8642C" transform="rotate(${5 - kick} ${x + 9} ${y + 4})"/>`,
      },
    ];
  });
}

// Shrugging with no signal, his arms rise and fall (StanPoses.kt shrugging, 5 units either way), so they come out of the picture too. `at` as for the limbs.
function withoutShrug(svg) {
  const made = svg.replace(
    /<path d="M-?116 0 Q[^>]*\/>\s*<circle [^>]*\/>/g,
    "",
  );
  if (made.includes("M-116 0 Q") || made.includes("M116 0 Q")) {
    throw new Error("Fire's art changed: the shrugging arms were not found");
  }
  return made;
}

function shrugArms() {
  return [-1, 0, 1].flatMap((k, i) =>
    [
      { name: `shrug-left${i}`, at: [70, 454, 150, 140], side: -1 },
      { name: `shrug-right${i}`, at: [600, 454, 150, 140], side: 1 },
    ].map(({ name, at, side }) => ({
      name,
      at,
      art: `<path d="M${116 * side} 0 Q${160 * side} -4 ${176 * side} ${-46 + 5 * k}" fill="none" stroke="#F3EEE3" stroke-width="10" stroke-linecap="round"/><circle cx="${177 * side}" cy="${-50 + 5 * k}" r="12" fill="#F3EEE3"/>`,
    })),
  );
}

// Busy with the aerial, Stan jiggles it (StanPoses.kt tuning), so his ears, the hand on the right one and the marks by it come out of the picture and are drawn at four points of the
// swing: the right ear 6 degrees either way, the left 3.5 and 1.4 radians ahead (StanShapes.kt ears and tune).
function withoutAerial(svg) {
  let removed = 0;
  const made = svg.replace(
    /<path d="M(-6 -96|6 -96|116 -10|34 -212|28 -196) [^>]*\/>|<circle cx="(-62" cy="-178|58" cy="-186|78" cy="-186)" [^>]*\/>/g,
    () => {
      removed += 1;
      return "";
    },
  );
  if (removed !== 8) {
    throw new Error("Fire's art changed: the aerial was not found");
  }
  return made;
}

function aerial(i) {
  const phase = (i * Math.PI) / 2;
  const tip = (base, degrees, length) => [
    +(base + length * Math.sin((degrees * Math.PI) / 180)).toFixed(1),
    +(-96 - length * Math.cos((degrees * Math.PI) / 180)).toFixed(1),
  ];
  const [lx, ly] = tip(-6, -34.3 + 3.5 * Math.sin(phase + 1.4), 99.3);
  const [rx, ry] = tip(6, 30 + 6 * Math.sin(phase), 104);
  const [hx, hy] = [rx + 20, ry];
  const stroke = (d, colour, width) =>
    `<path d="${d}" fill="none" stroke="${colour}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"/>`;
  const dot = (x, y, r, colour) =>
    `<circle cx="${x}" cy="${y}" r="${r}" fill="${colour}"/>`;
  return [
    stroke(`M-6 -96 L${lx} ${ly}`, "#F3EEE3", 9),
    stroke(`M6 -96 L${rx} ${ry}`, "#F3EEE3", 9),
    dot(lx, ly, 9, "#E8642C"),
    dot(rx, ry, 9, "#E8642C"),
    stroke(
      `M116 -10 Q190 -60 ${hx + 74} ${hy + 46} Q${hx + 54} ${hy + 10} ${hx} ${hy}`,
      "#F3EEE3",
      10,
    ),
    dot(hx, hy, 12, "#F3EEE3"),
    stroke(
      `M${rx - 24} ${ry - 26} Q${rx - 12} ${ry - 38} ${rx + 2} ${ry - 34}`,
      "#E8642C",
      6,
    ),
    stroke(
      `M${rx - 30} ${ry - 10} Q${rx - 34} ${ry - 24} ${rx - 26} ${ry - 34}`,
      "#E8642C",
      6,
    ),
  ].join("");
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

// The opening at launch (StanArtOpening): Stan without his legs and feet, so the channel can stand him up, from Fire's awake and content pictures. Asleep and waving are those with Fire's
// own face and raised hand (StanShapes.kt).
function openingPictures(brand) {
  const read = (mood) =>
    fs.readFileSync(path.join(brand, `stan-${mood}.svg`), "utf-8");
  const change = (svg, from, to) => {
    const made = svg.replace(from, to);
    if (made === svg) throw new Error(`Fire's art changed: ${from}`);
    return made;
  };
  const body = (svg) =>
    change(
      change(
        change(svg, /<rect x="-290" [^>]*\/>/, ""),
        /<path d="M-?55 86 [^>]*\/>\s*<path d="M55 86 [^>]*\/>/,
        "",
      ),
      /<rect x="-91" [^>]*\/>\s*<rect x="45" [^>]*\/>/,
      "",
    );
  const awake = body(read("awake"));
  const line = (d) =>
    `<path d="${d}" fill="none" stroke="#F3EEE3" stroke-width="7" stroke-linecap="round"/>`;
  const face = `${line("M-72 -16 Q-58 2 -44 -16")}${line("M-12 -16 Q2 2 16 -16")}<circle cx="-28" cy="28" r="7" fill="none" stroke="#F3EEE3" stroke-width="6"/>`;
  const eyes = /<ellipse [\s\S]*?<path d="M-48 22 [^>]*\/>/;
  const content = body(read("content"));
  const wave = (hx, hy) =>
    change(
      change(
        content,
        /M116 0 Q165 -20 170 -70/,
        `M116 0 Q165 -20 ${hx} ${hy + 4}`,
      ),
      /cx="170" cy="-74"/,
      `cx="${hx}" cy="${hy}"`,
    ).replace(/<path d="M(190 -104|148 -108) [^>]*\/>/g, "");
  return {
    doze: change(awake, eyes, face),
    awake,
    wave0: wave(156, -79),
    wave1: wave(170, -69),
    wave2: wave(184, -79),
  };
}

async function renderPiece(browser, name, width, height, svg) {
  const page = await browser.newPage({ viewport: { width, height } });
  await page.setContent(
    `<style>body{margin:0}svg{display:block}</style>${svg}`,
  );
  await page.screenshot({
    path: path.join(root, "src", "images", "stan", `opening-${name}.png`),
    omitBackground: true,
  });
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
          ? withoutLimbs(withoutSparks(art))
          : screen === "no-signal"
            ? withoutShrug(withoutQuestion(art))
            : withoutAerial(art);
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
  // The question mark at Fire's 96 units, 1.72 times, its baseline 150 px down the middle of a 120 x 180 picture.
  {
    const page = await browser.newPage({
      viewport: { width: 120, height: 180 },
    });
    await page.setContent(
      `<style>${css}body{margin:0}svg{display:block}</style><svg width="120" height="180" viewBox="-34.88 -87.21 69.77 104.65"><text x="0" y="0" text-anchor="middle" font-family="Ranchers" font-size="96" fill="#E8642C">?</text></svg>`,
    );
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({
      path: path.join(out, "question.png"),
      omitBackground: true,
    });
    await page.close();
  }
  for (const {
    name,
    at: [x, y, width, height],
    art,
    turn = -7,
  } of [...limbs(), ...shrugArms().map((arm) => ({ ...arm, turn: 0 }))]) {
    const page = await browser.newPage({
      viewport: { width: 1920, height: 1080 },
    });
    await page.setContent(
      `<style>body{margin:0}svg{display:block}</style><svg width="1920" height="1080"><g transform="translate(560 580) rotate(${turn}) scale(1.72)">${art}</g></svg>`,
    );
    await page.screenshot({
      path: path.join(out, `${name}.png`),
      clip: { x: 150 + x, y, width, height },
      omitBackground: true,
    });
    await page.close();
  }
  // The aerial's four pictures: for the standby screen the ears and arm alone, -80 to 200 by -236 to -4 of Stan's units, at 272, 174 of his picture; for the setup screens the whole
  // 440 x 381 picture of busy Stan, laid over his first one.
  const tuning = fs.readFileSync(
    path.join(fire, "art", "brand", "stan-tuning.svg"),
    "utf-8",
  );
  const dome = /<path d="M-22 -88 [^>]*\/>/;
  for (let i = 0; i < 4; i++) {
    const stage = await browser.newPage({
      viewport: { width: 1920, height: 1080 },
    });
    await stage.setContent(
      `<style>body{margin:0}svg{display:block}</style><svg width="1920" height="1080"><g transform="translate(560 580) scale(1.72)">${aerial(i)}</g></svg>`,
    );
    await stage.screenshot({
      path: path.join(out, `aerial${i}.png`),
      clip: { x: 150 + 272, y: 174, width: 482, height: 400 },
      omitBackground: true,
    });
    await stage.close();
    const setup = await browser.newPage({
      viewport: { width: 440, height: 381 },
    });
    await setup.setContent(
      `<style>body{margin:0;background:#1C1B19}svg{display:block}</style>${withoutAerial(
        tuning,
      )
        .replace("<svg ", '<svg width="440" height="381" ')
        .replace(dome, (cap) => aerial(i) + cap)}`,
    );
    await setup.screenshot({
      path: path.join(
        root,
        "src",
        "images",
        "art",
        `stan-tuning-aerial${i}.png`,
      ),
    });
    await setup.close();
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
  // His other faces (StanScenes.kt standby, StanPoses.kt shrugging): his screen alone, 144 x 136 at 1.72 times, with other eyes. Looking out from the aerial, and five places from
  // side to side with no signal.
  const eyes = (px, py) =>
    [-58, 2]
      .map(
        (x) =>
          `<ellipse cx="${x}" cy="-14" rx="12" ry="16" fill="#F3EEE3"/><circle cx="${x + px}" cy="${-14 + py}" r="6" fill="#1C1B19"/>`,
      )
      .join("");
  const stroke = (d, width) =>
    `<path d="${d}" fill="none" stroke="#F3EEE3" stroke-width="${width}" stroke-linecap="round"/>`;
  const faces = [
    [
      "tuning0",
      eyes(0, 1) +
        stroke("M-52 18 Q-28 44 -4 18", 7) +
        '<circle cx="-86" cy="12" r="9" fill="#E8642C"/><circle cx="30" cy="12" r="9" fill="#E8642C"/>',
    ],
    ...[-6, -3, 0, 3, 6].map((px, i) => [
      `no-signal${i}`,
      eyes(px, 0) +
        stroke("M-72 -42 L-46 -46", 6) +
        stroke("M-10 -52 L16 -42", 6) +
        stroke("M-46 32 L-12 26", 7),
    ]),
  ];
  for (const [name, face] of faces) {
    const page = await browser.newPage({
      viewport: { width: 248, height: 234 },
    });
    await page.setContent(
      `<style>body{margin:0}svg{display:block}</style><svg width="248" height="234" viewBox="-100 -70 144 136" preserveAspectRatio="none"><rect x="-100" y="-70" width="144" height="136" rx="30" fill="#1C1B19"/>${face}</svg>`,
    );
    await page.screenshot({
      path: path.join(out, `face-${name}.png`),
      omitBackground: true,
    });
    await page.close();
  }
  // The static on his screen as Fire makes it (StanNoise.kt: 48 x 45 warm greys, 40 to 240, drawn with hard pixels), cut to the screen's shape (144 x 136 with 30 corners, 1.72
  // times), and again turned 7 degrees for a Stan in trouble. Four of Fire's six frames, from a fixed seed.
  for (let i = 0; i < 4; i++) {
    for (const [name, turn, width, height] of [
      ["static", 0, 248, 234],
      ["static-tilt", -7, 276, 264],
    ]) {
      const page = await browser.newPage({ viewport: { width, height } });
      await page.setContent(
        `<style>body{margin:0}canvas{display:block}</style><canvas width="${width}" height="${height}"></canvas>`,
      );
      await page.evaluate(
        ([seed, degrees]) => {
          let state = seed;
          const random = () => {
            state = (state * 48271) % 2147483647;
            return state / 2147483647;
          };
          const tile = document.createElement("canvas");
          tile.width = 48;
          tile.height = 45;
          const pixels = tile.getContext("2d").createImageData(48, 45);
          for (let p = 0; p < pixels.data.length; p += 4) {
            const v = 40 + random() * 200;
            pixels.data.set([v, v * 0.97, v * 0.9, 255], p);
          }
          tile.getContext("2d").putImageData(pixels, 0, 0);
          const canvas = document.querySelector("canvas");
          const to = canvas.getContext("2d");
          to.translate(canvas.width / 2, canvas.height / 2);
          to.rotate((degrees * Math.PI) / 180);
          to.beginPath();
          to.roundRect(-124, -117, 248, 234, 52);
          to.clip();
          to.imageSmoothingEnabled = false;
          to.drawImage(tile, -124, -117, 248, 234);
        },
        [22436 + i, turn],
      );
      await page.screenshot({
        path: path.join(out, `${name}${i}.png`),
        omitBackground: true,
      });
      await page.close();
    }
  }
  for (const [name, art] of Object.entries(
    openingPictures(path.join(fire, "art", "brand")),
  )) {
    await renderPiece(
      browser,
      name,
      900,
      780,
      art.replace("<svg ", '<svg width="900" height="780" '),
    );
  }
  // His feet, which stay on the floor, and the shadow under them at its narrowest (200 by 20).
  await renderPiece(
    browser,
    "feet",
    273,
    30,
    '<svg width="273" height="30"><rect width="69" height="30" rx="15" fill="#E8642C"/><rect x="204" width="69" height="30" rx="15" fill="#E8642C"/></svg>',
  );
  await renderPiece(
    browser,
    "shadow",
    400,
    40,
    '<svg width="400" height="40"><ellipse cx="200" cy="20" rx="200" ry="20" fill="#000" opacity=".4"/></svg>',
  );
  await browser.close();
})();
