// Build the app with bsc. With SB_DEBUG_SIGNIN=1 in the environment the build turns the debug-only sign-in allowance on (docs/debug-signin.md):
// bsc is told bs_const SB_DEBUG_SIGNIN=true through a generated config under out/, so the committed manifest stays false. Run through
// `npm run build:debug` (a sideload build for a throwaway test server) or directly. `npm run build` (this script without the variable) never sets it.
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const root = path.resolve(__dirname, "..");
const bsc = path.join(root, "node_modules", ".bin", "bsc");
const debug = process.env.SB_DEBUG_SIGNIN === "1";

const args = [];
if (debug) {
  const base = JSON.parse(
    fs.readFileSync(path.join(root, "bsconfig.json"), "utf-8"),
  );
  const config = {
    ...base,
    rootDir: path.join(root, "src"),
    outDir: path.join(root, "out"),
    manifest: { bs_const: { SB_DEBUG_SIGNIN: true } },
  };
  fs.mkdirSync(path.join(root, "out"), { recursive: true });
  const file = path.join(root, "out", "bsconfig.debug-signin.json");
  fs.writeFileSync(file, JSON.stringify(config, null, 2));
  args.push("--project", file, "--cwd", root);
  console.log(
    "DEBUG BUILD: password sign-in to a private IP test server is allowed (docs/debug-signin.md). Do not release this build.",
  );
}

// The staging folder says what it was built as: a debug sign-in build leaves a marker that scripts/deploy.js refuses to sideload without
// --debug; every other build removes a marker an earlier debug build left.
const staging = path.join(root, "out", ".roku-deploy-staging");
const marker = path.join(staging, ".debug-signin");
fs.rmSync(marker, { force: true });
fs.rmSync(path.join(staging, "debug-preset.json"), { force: true });
execFileSync(bsc, args, { cwd: root, stdio: "inherit" });
if (debug) fs.writeFileSync(marker, "SB_DEBUG_SIGNIN\n");

// A debug build may carry the throwaway test server's sign-in (debug-preset.local.json, git-ignored; scripts/debug-preset.js writes
// it from the throwaway server's credentials.env) as pkg:/debug-preset.json, so a device test signs in without typing. Only a debug
// build gets it, and only when the address is an http URL whose host is a private IPv4 literal; every other build removes it.
const preset = path.join(staging, "debug-preset.json");
fs.rmSync(preset, { force: true });
const presetSource = path.join(root, "debug-preset.local.json");
if (debug && fs.existsSync(presetSource)) {
  // Fixed messages only: a parse error's text can quote the file, and the file holds a password.
  let value;
  try {
    value = JSON.parse(fs.readFileSync(presetSource, "utf-8"));
  } catch {
    console.error("debug-preset.local.json is not valid JSON. Not packaged.");
    process.exit(1);
  }
  const text = (v) => typeof v === "string" && v.length > 0;
  if (
    !value ||
    !text(value.address) ||
    !text(value.username) ||
    !text(value.password)
  ) {
    console.error(
      "debug-preset.local.json needs non-empty address, username and password. Not packaged.",
    );
    process.exit(1);
  }
  if (!privateHttpAddress(value.address)) {
    console.error(
      "debug-preset.local.json: the address must be http://<private IPv4>[:port]. Not packaged.",
    );
    process.exit(1);
  }
  fs.writeFileSync(
    preset,
    JSON.stringify({
      address: value.address,
      username: value.username,
      password: value.password,
    }),
    { mode: 0o600 },
  );
  console.warn(
    "DEBUG BUILD: packaged the throwaway sign-in preset (debug-preset.json). Throwaway server and credentials only.",
  );
}

// http://<private IPv4 literal>[:port], strictly: four decimal octets 0-255 without leading zeros, port 1-65535, nothing else.
function privateHttpAddress(address) {
  const m =
    /^http:\/\/((?:0|[1-9][0-9]{0,2})\.(?:0|[1-9][0-9]{0,2})\.(?:0|[1-9][0-9]{0,2})\.(?:0|[1-9][0-9]{0,2}))(?::([1-9][0-9]{0,4}))?\/?$/.exec(
      address,
    );
  if (!m) return false;
  const o = m[1].split(".").map(Number);
  if (o.some((n) => n > 255)) return false;
  if (m[2] !== undefined && Number(m[2]) > 65535) return false;
  return (
    o[0] === 10 ||
    (o[0] === 172 && o[1] >= 16 && o[1] <= 31) ||
    (o[0] === 192 && o[1] === 168)
  );
}
