// Runs one headless test file ON A ROKU: packages the transpiled sources it needs plus the test file as a tiny channel and
// sideloads it. The test's `main()` is the channel entry; its FAIL and DONE lines appear on the device's debug console
// (telnet <device> 8085). For finding device-only differences (boxed types, val(), regex, JSON) that brs does not show.
//
//   npm run build
//   node --env-file=.env scripts/device-test.js jfaddress.test.brs jellyfin/JfAddress
//   node --env-file=.env scripts/device-test.js <test file in tests/> <source module> [<source module> ...]
//   node --env-file=.env scripts/device-test.js <test file in tests/> --auto [--with <helper file in tests/> ...]
//   node --env-file=.env scripts/device-test.js <test file in tests/> --all [--with <helper file in tests/> ...]
//
// --auto packages only the modules the test calls (followed transitively); --all packages every built module under source/ except main.brs (the app's entry); --with adds a tests/*.helpers.brs file.
//
// The source modules are the same list the test-runner section for that test uses (scripts/test-runner.js). Synthetic
// test data only; this replaces the sideloaded channel, so redeploy the app afterwards.
const fs = require("fs");
const path = require("path");
const { deploy } = require("roku-deploy");

const root = path.join(__dirname, "..");
const staging = path.join(root, "out", ".roku-deploy-staging");
const [testFile, ...rest] = process.argv.slice(2);
const helpers = [];
let modules = [];
let all = false;
let auto = false;
// --dry: assemble the package and run it with brs here instead of deploying (checks the renames and module choice).
let dry = false;
for (let i = 0; i < rest.length; i++) {
  if (rest[i] === "--all") all = true;
  else if (rest[i] === "--auto") auto = true;
  else if (rest[i] === "--dry") dry = true;
  else if (rest[i] === "--with") helpers.push(rest[++i]);
  else modules.push(rest[i]);
}
const base = path.join(staging, "source");
const listModules = () => {
  const walk = (dir) =>
    fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
      const full = path.join(dir, e.name);
      if (e.isDirectory()) return walk(full);
      return e.name.endsWith(".brs")
        ? [path.relative(base, full).slice(0, -4)]
        : [];
    });
  return fs.existsSync(base)
    ? walk(base).filter((m) => !/(^|\/)main$/.test(m))
    : [];
};
const stripComments = (text) => text.replace(/'.*$/gm, "");
const definedIn = (text) =>
  [...text.matchAll(/^\s*(?:sub|function)\s+([A-Za-z_]\w*)/gim)].map((m) =>
    m[1].toLowerCase(),
  );
const calledIn = (text) =>
  new Set(
    [...stripComments(text).matchAll(/\b([A-Za-z_]\w*)\s*\(/g)].map((m) =>
      m[1].toLowerCase(),
    ),
  );
// --auto: only the modules the test (and its helpers) call, followed transitively, plus bslib.
if (auto) {
  const owner = {};
  // Vector data the test runner compiles (out/tests/*.generated.brs) counts as modules too, named "../../tests/<file>".
  const generated = path.join(root, "out", "tests");
  if (fs.existsSync(generated))
    for (const g of fs
      .readdirSync(generated)
      .filter((f) => f.endsWith(".generated.brs")))
      for (const f of definedIn(
        fs.readFileSync(path.join(generated, g), "utf-8"),
      ))
        if (!(f in owner)) owner[f] = `../../tests/${g.slice(0, -4)}`;
  for (const m of listModules())
    for (const f of definedIn(
      fs.readFileSync(path.join(base, `${m}.brs`), "utf-8"),
    ))
      if (!(f in owner)) owner[f] = m;
  const own = [testFile, ...helpers].map((f) =>
    fs.readFileSync(path.join(root, "tests", f), "utf-8"),
  );
  // tests/*.helpers.brs files a test calls into are added as helpers (as --with would).
  const helperOwner = {};
  for (const h of fs
    .readdirSync(path.join(root, "tests"))
    .filter((f) => f.endsWith(".helpers.brs")))
    for (const f of definedIn(
      fs.readFileSync(path.join(root, "tests", h), "utf-8"),
    ))
      if (!(f in helperOwner)) helperOwner[f] = h;
  const chosen = new Set();
  const todo = [...own];
  // A function the test or a helper defines itself is never looked up elsewhere.
  const ownDefs = new Set(own.flatMap(definedIn));
  while (todo.length) {
    for (const c of calledIn(todo.pop())) {
      if (ownDefs.has(c)) continue;
      const h = helperOwner[c];
      if (h && !helpers.includes(h)) {
        helpers.push(h);
        const text = fs.readFileSync(path.join(root, "tests", h), "utf-8");
        for (const f of definedIn(text)) ownDefs.add(f);
        todo.push(text);
        continue;
      }
      if (h) continue;
      const m = owner[c];
      if (m && !chosen.has(m)) {
        chosen.add(m);
        todo.push(fs.readFileSync(path.join(base, `${m}.brs`), "utf-8"));
      }
    }
  }
  if (fs.existsSync(path.join(base, "bslib.brs"))) chosen.add("bslib");
  modules = [...chosen];
}
if (all) {
  const walk = (dir) =>
    fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
      const full = path.join(dir, e.name);
      if (e.isDirectory()) return walk(full);
      return e.name.endsWith(".brs")
        ? [path.relative(base, full).slice(0, -4)]
        : [];
    });
  if (fs.existsSync(base))
    modules = walk(base).filter((m) => m !== "main" && !/(^|\/)main$/.test(m));
}
if (!testFile || modules.length === 0) {
  console.error(
    "Usage: device-test.js <test file in tests/> <source module> [...]",
  );
  process.exit(1);
}
if (!fs.existsSync(path.join(staging, "manifest"))) {
  console.error("Nothing built yet. Run `npm run build` first.");
  process.exit(1);
}
const host = process.env.ROKU_DEVICE_IP;
const password = process.env.ROKU_DEV_PASSWORD;
if (!dry && (!host || !password)) {
  console.error("Set ROKU_DEVICE_IP and ROKU_DEV_PASSWORD in .env.");
  process.exit(1);
}

const dir = path.join(root, "out", "device-test");
fs.rmSync(dir, { recursive: true, force: true });
fs.mkdirSync(path.join(dir, "source"), { recursive: true });
const manifest = fs
  .readFileSync(path.join(staging, "manifest"), "utf-8")
  .replace(/^title=.*$/m, "title=StationBreak device test")
  // The test channel packs no images/, so the art keys would point at nothing.
  .replace(/^(mm_icon_focus|splash_screen)_\w+=.*\n/gm, "");
fs.writeFileSync(path.join(dir, "manifest"), manifest);
for (const m of modules) {
  const from = path.join(staging, "source", `${m}.brs`);
  if (!fs.existsSync(from)) {
    console.error(`No built module ${m} (looked for source/${m}.brs).`);
    process.exit(1);
  }
  fs.copyFileSync(
    from,
    path.join(
      dir,
      "source",
      // Letters, digits and "_" only: the device does not load a source file named with extra dots (x.generated.brs).
      `${m.replace(/^(\.\.\/)+/, "gen_").replace(/[^A-Za-z0-9_]/g, "_")}.brs`,
    ),
  );
}
// A Roku refuses a local variable that shares a function's name (brs allows it). A test or helper function whose name is used as a
// local (or parameter) in a packaged module is renamed in the test and helper text only (T_<name>); the sources are untouched.
const sourceTexts = modules.map((m) =>
  stripComments(fs.readFileSync(path.join(base, `${m}.brs`), "utf-8")),
);
const localsInSources = new Set();
for (const t of sourceTexts) {
  for (const m of t.matchAll(/^\s*([A-Za-z_]\w*)\s*=(?!=)/gm))
    localsInSources.add(m[1].toLowerCase());
  for (const m of t.matchAll(/^\s*for\s+(?:each\s+)?([A-Za-z_]\w*)/gim))
    localsInSources.add(m[1].toLowerCase());
  for (const m of t.matchAll(/^\s*(?:sub|function)\s+\w+\s*\(([^)]*)\)/gim))
    for (const p of m[1].split(","))
      if (p.trim()) localsInSources.add(p.trim().split(/\s+/)[0].toLowerCase());
}
const testTexts = [testFile, ...helpers].map((f) =>
  fs.readFileSync(path.join(root, "tests", f), "utf-8"),
);
const clashing = [
  ...new Set(
    testTexts.flatMap(definedIn).filter((f) => localsInSources.has(f)),
  ),
].filter((f) => f !== "main");
const renamed = (text) =>
  clashing.reduce(
    (t, f) =>
      t.replace(new RegExp(`(?<![.\\w])${f}(?=\\s*\\()`, "gi"), `T_${f}`),
    text,
  );
if (clashing.length)
  console.log(
    `Renamed for the device: ${clashing.join(", ")} (test text only).`,
  );
// The first line main() prints, so a console reader (scripts/device-sweep.js) can ignore output replayed from an earlier run.
const marker = `SBTEST BEGIN ${testFile} ${Date.now()}`;
const withMarker = (text) =>
  text.replace(
    /^(\s*sub\s+main\s*\([^)]*\)[^\n]*\n)/im,
    `$1    print "${marker}"\n`,
  );
fs.writeFileSync(
  path.join(dir, "source", "test.brs"),
  withMarker(renamed(testTexts[0])),
);
// A helper that defines a function the test (or an earlier helper) also defines would be a duplicate on the device: that helper's own
// copy is renamed inside the helper's text only (H<n>_<name>), so the helper keeps using its own.
const seen = new Set(definedIn(testTexts[0]));
helpers.forEach((h, i) => {
  let text = renamed(testTexts[i + 1]);
  for (const f of definedIn(text).filter((f) => seen.has(f)))
    text = text.replace(
      new RegExp(`(?<![.\\w])${f}(?=\\s*\\()`, "gi"),
      `H${i}_${f}`,
    );
  definedIn(text).forEach((f) => seen.add(f));
  fs.writeFileSync(path.join(dir, "source", `helper${i}.brs`), text);
});
fs.writeFileSync(path.join(dir, ".marker"), marker);

if (dry) {
  const { execFileSync } = require("child_process");
  const files = fs
    .readdirSync(path.join(dir, "source"))
    .map((f) => path.join(dir, "source", f));
  try {
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      files,
      { cwd: root, encoding: "utf-8", maxBuffer: 1 << 26 },
    );
    console.log(out.trim().split("\n").slice(-3).join("\n"));
  } catch (e) {
    console.log(`brs failed: ${String(e.stdout || e.message).slice(-500)}`);
    process.exit(1);
  }
  process.exit(0);
}
console.log(
  `Deploying ${testFile} with ${modules.length} module(s). Watch the debug console (port 8085) for FAIL and DONE lines.`,
);
deploy({
  host,
  password,
  rootDir: dir,
  stagingDir: path.join(root, "out", "device-test-staging"),
  files: ["manifest", "source/**/*.*"],
  outDir: path.join(root, "out", "device-test-zip"),
  deleteInstalledChannel: true,
})
  .then(() => console.log("Deployed. The test runs on launch."))
  .catch((error) => {
    console.error(`Deploy failed: ${error.message}`);
    process.exit(1);
  });
