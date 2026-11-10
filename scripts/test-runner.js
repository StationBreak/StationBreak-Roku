// Headless core tests. Exits non-zero if any test fails; prints a success line only
// after every assertion has actually run.
const { execFileSync, execSync } = require("child_process");
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");
const results = [];

function record(name, ok, detail) {
  results.push({ name, ok });
  console.log(`${ok ? "PASS" : "FAIL"} ${name}${ok ? "" : `: ${detail}`}`);
}

// 1. Compile src/ to out/.
execSync("npx bsc", { cwd: root, stdio: "inherit" });

// 2. CoreVersion(), run headlessly with @rokucommunity/brs against the compiled file.
try {
  const compiled = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
    "Version.brs",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [compiled, path.join(root, "tests", "core.test.brs")],
    { cwd: root, encoding: "utf-8" },
  );
  record(
    "CoreVersion",
    out.includes("PASS CoreVersion") && !out.includes("FAIL"),
    out.trim(),
  );
} catch (e) {
  record("CoreVersion", false, e.message);
}

// 3. fnv1a64 vector file: runs in Node because the headless runner cannot read it.
try {
  const file = path.resolve(
    root,
    "..",
    "stationbreaktv",
    "docs",
    "rules-format",
    "vectors",
    "fnv1a64.json",
  );
  const data = JSON.parse(fs.readFileSync(file, "utf-8"));
  const ok = Array.isArray(data.vectors) && data.vectors.length > 0;
  record("fnv1a64 vectors present", ok, 'no "vectors" array, or it is empty');
} catch (e) {
  record("fnv1a64 vectors present", false, e.message);
}

const failed = results.filter((r) => !r.ok).length;
console.log(`${results.length - failed} passed, ${failed} failed`);
process.exit(failed === 0 ? 0 : 1);
