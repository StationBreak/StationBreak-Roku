// Runs headless test files ON A ROKU, one after another, unattended: for each, scripts/device-test.js --auto packages and sideloads it,
// then this reads the device's debug console (port 8085) until the test's DONE line, a crash, or a timeout, and prints one summary line
// plus every FAIL line. Synthetic test data only. Replaces the sideloaded channel; redeploy the app afterwards.
//
//   npm run build
//   node --env-file=.env scripts/device-sweep.js                 every tests/*.test.brs except the device probes
//   node --env-file=.env scripts/device-sweep.js day lineup      only these
const fs = require("fs");
const net = require("net");
const path = require("path");
const { execFileSync } = require("child_process");

const root = path.join(__dirname, "..");
const host = process.env.ROKU_DEVICE_IP;
if (!host || !process.env.ROKU_DEV_PASSWORD) {
  console.error("Set ROKU_DEVICE_IP and ROKU_DEV_PASSWORD in .env.");
  process.exit(1);
}
// The vector tests read files the headless runner generates from the reference checkout (out/tests/*.generated.brs). Without them
// the packaged tests crash on the device for a reason that is not the device's: run `node scripts/test-runner.js` first.
for (const need of ["vectors.generated.brs", "lineup.generated.brs"])
  if (!fs.existsSync(path.join(root, "out", "tests", need))) {
    console.error(
      `out/tests/${need} is missing: run node scripts/test-runner.js (with the reference checkout beside this repo) first.`,
    );
    process.exit(1);
  }
const asked = process.argv.slice(2);
const names = (
  asked.length
    ? asked
    : fs
        .readdirSync(path.join(root, "tests"))
        .filter((f) => f.endsWith(".test.brs"))
        .map((f) => f.slice(0, -".test.brs".length))
).filter((n) => !n.startsWith("deviceprobe"));
// 20 minutes per file: strictjson takes about 9.7 min on a Streaming Stick (device run 2026-11-14), too close to 10.
const TIMEOUT_MS = Number(process.env.SB_SWEEP_TIMEOUT_MS || 1200000);
// A crash or a compile error on the device ends the run without a DONE line.
const CRASH =
  /runtime error|Syntax Error|Type Mismatch|BrightScript Debugger|STOP \(runtime|compile error/i;

// Console text from the moment the socket opens. On connect the device first replays earlier output; the sweep notes how much has
// arrived before it deploys (`from`) and reads only what follows, so a replayed DONE or crash is never counted.
function listen() {
  const state = { text: "", from: -1 };
  let finish;
  const result = new Promise((resolve) => (finish = resolve));
  const socket = net.connect(8085, host);
  const timer = setTimeout(() => {
    socket.destroy();
    finish({ timedOut: true });
  }, TIMEOUT_MS);
  let ending = false;
  const check = () => {
    if (state.from < 0 || ending) return;
    const fresh = state.text.slice(state.from);
    if (/DONE\b/.test(fresh) || CRASH.test(fresh)) {
      ending = true;
      setTimeout(() => {
        clearTimeout(timer);
        socket.destroy();
        finish({ timedOut: false });
      }, 1500);
    }
  };
  socket.on("data", (d) => {
    state.text += d.toString("utf-8");
    check();
  });
  socket.on("error", () => {
    clearTimeout(timer);
    finish({ timedOut: false, error: true });
  });
  return { result, socket, state, check };
}

(async () => {
  const summary = [];
  for (const name of names) {
    const { result, socket, state, check } = listen();
    await new Promise((r) => socket.once("connect", r).once("error", r));
    // Let the replay of earlier output arrive, then mark where this test's output begins.
    await new Promise((r) => setTimeout(r, 2500));
    state.from = state.text.length;
    try {
      execFileSync(
        "node",
        [path.join(__dirname, "device-test.js"), `${name}.test.brs`, "--auto"],
        { cwd: root, stdio: ["ignore", "ignore", "pipe"], env: process.env },
      );
    } catch (e) {
      socket.destroy();
      // device-test.js prints only fixed text and roku-deploy's message (never the password).
      const why =
        String(e.stderr || "")
          .trim()
          .split("\n")
          .pop() || "";
      summary.push(`${name}: DEPLOY FAILED ${why.slice(0, 160)}`);
      console.log(summary[summary.length - 1]);
      continue;
    }
    check();
    const { timedOut, error } = await result;
    const text = state.text.slice(Math.max(state.from, 0));
    const lines = text.split(/\r?\n/);
    const done = lines.find((l) => /DONE\b/.test(l));
    const fails = lines.filter((l) => /^FAIL\b/.test(l.trim()));
    const crash = lines.find((l) => CRASH.test(l));
    const pass = lines.filter((l) => /^PASS\b/.test(l.trim())).length;
    let line = `${name}: `;
    if (crash && !done) line += `CRASH ${crash.trim().slice(0, 200)}`;
    else if (done) line += done.trim();
    else if (timedOut) line += `TIMEOUT (${pass} PASS lines seen)`;
    else if (error) line += "CONSOLE UNREACHABLE";
    else line += `ENDED ${pass} PASS, no DONE line`;
    summary.push(line);
    console.log(line);
    for (const f of fails) console.log(`  ${f.trim().slice(0, 200)}`);
  }
  console.log("\nSUMMARY");
  for (const s of summary) console.log(s);
})();
