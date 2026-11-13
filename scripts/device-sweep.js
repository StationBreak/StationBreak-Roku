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
const asked = process.argv.slice(2);
const names = (
  asked.length
    ? asked
    : fs
        .readdirSync(path.join(root, "tests"))
        .filter((f) => f.endsWith(".test.brs"))
        .map((f) => f.slice(0, -".test.brs".length))
).filter((n) => !n.startsWith("deviceprobe"));
const TIMEOUT_MS = Number(process.env.SB_SWEEP_TIMEOUT_MS || 600000);
// A crash or a compile error on the device ends the run without a DONE line.
const CRASH =
  /runtime error|Syntax Error|Type Mismatch|BrightScript Debugger|STOP \(runtime|compile error/i;

// Collects console text from the moment it is opened until `done` matches, or the timeout.
function listen() {
  let text = "";
  let finish;
  const result = new Promise((resolve) => (finish = resolve));
  const socket = net.connect(8085, host);
  const timer = setTimeout(() => {
    socket.destroy();
    finish({ text, timedOut: true });
  }, TIMEOUT_MS);
  socket.on("data", (d) => {
    text += d.toString("utf-8");
    if (/DONE\b/.test(text) || CRASH.test(text)) {
      setTimeout(() => {
        clearTimeout(timer);
        socket.destroy();
        finish({ text, timedOut: false });
      }, 1500);
    }
  });
  socket.on("error", () => {
    clearTimeout(timer);
    finish({ text, timedOut: false, error: true });
  });
  return { result, socket };
}

(async () => {
  const summary = [];
  for (const name of names) {
    const { result, socket } = listen();
    await new Promise((r) => socket.once("connect", r).once("error", r));
    try {
      execFileSync(
        "node",
        [path.join(__dirname, "device-test.js"), `${name}.test.brs`, "--auto"],
        { cwd: root, stdio: "ignore", env: process.env },
      );
    } catch {
      socket.destroy();
      summary.push(`${name}: DEPLOY FAILED`);
      console.log(summary[summary.length - 1]);
      continue;
    }
    const { text, timedOut, error } = await result;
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
