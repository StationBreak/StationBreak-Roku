// Runs one headless test file ON A ROKU: packages the transpiled sources it needs plus the test file as a tiny channel and
// sideloads it. The test's `main()` is the channel entry; its FAIL and DONE lines appear on the device's debug console
// (telnet <device> 8085). For finding device-only differences (boxed types, val(), regex, JSON) that brs does not show.
//
//   npm run build
//   node --env-file=.env scripts/device-test.js jfaddress.test.brs jellyfin/JfAddress
//   node --env-file=.env scripts/device-test.js <test file in tests/> <source module> [<source module> ...]
//   node --env-file=.env scripts/device-test.js <test file in tests/> --all [--with <helper file in tests/> ...]
//
// --all packages every built module under source/ except main.brs (the app's entry); --with adds a tests/*.helpers.brs file.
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
for (let i = 0; i < rest.length; i++) {
  if (rest[i] === "--all") all = true;
  else if (rest[i] === "--with") helpers.push(rest[++i]);
  else modules.push(rest[i]);
}
if (all) {
  const base = path.join(staging, "source");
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
if (!host || !password) {
  console.error("Set ROKU_DEVICE_IP and ROKU_DEV_PASSWORD in .env.");
  process.exit(1);
}

const dir = path.join(root, "out", "device-test");
fs.rmSync(dir, { recursive: true, force: true });
fs.mkdirSync(path.join(dir, "source"), { recursive: true });
const manifest = fs
  .readFileSync(path.join(staging, "manifest"), "utf-8")
  .replace(/^title=.*$/m, "title=StationBreak device test");
fs.writeFileSync(path.join(dir, "manifest"), manifest);
for (const m of modules) {
  const from = path.join(staging, "source", `${m}.brs`);
  if (!fs.existsSync(from)) {
    console.error(`No built module ${m} (looked for source/${m}.brs).`);
    process.exit(1);
  }
  fs.copyFileSync(
    from,
    path.join(dir, "source", `${m.replace(/\//g, "_")}.brs`),
  );
}
fs.copyFileSync(
  path.join(root, "tests", testFile),
  path.join(dir, "source", "test.brs"),
);
helpers.forEach((h, i) =>
  fs.copyFileSync(
    path.join(root, "tests", h),
    path.join(dir, "source", `helper${i}.brs`),
  ),
);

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
