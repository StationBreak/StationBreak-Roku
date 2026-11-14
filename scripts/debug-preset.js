// Writes debug-preset.local.json (git-ignored) from a throwaway test server's credentials.env, so `npm run build:debug` can package a
// sign-in preset and a device test signs in without typing (docs/debug-signin.md). No human step, and no value is ever printed.
//
//   node scripts/debug-preset.js <path to the throwaway server's credentials.env> http://<private IPv4>[:port]
//
// THROWAWAY SERVER ONLY: synthetic media and generated credentials (the Vega repo's tools/throwaway-server). Never a real server.
// It uses the non-admin user (SB_USER, SB_USER_PASSWORD), never the admin.
const fs = require("fs");
const path = require("path");

const [envFile, address] = process.argv.slice(2);
if (!envFile || !address) {
  console.error(
    "Usage: debug-preset.js <credentials.env> http://<private IPv4>[:port]",
  );
  process.exit(1);
}
if (
  !/^http:\/\/(10|172\.(1[6-9]|2[0-9]|3[01])|192\.168)\.[0-9.]+(:[0-9]{1,5})?\/?$/.test(
    address,
  )
) {
  console.error(
    "The address must be http://<private IPv4>[:port] (a throwaway test server on the LAN).",
  );
  process.exit(1);
}
const values = {};
for (const line of fs.readFileSync(envFile, "utf-8").split("\n")) {
  const m = /^([A-Z_]+)=(.*)$/.exec(line.trim());
  if (m) values[m[1]] = m[2].replace(/^["']|["']$/g, "");
}
if (!values.SB_USER || !values.SB_USER_PASSWORD) {
  console.error("The file has no SB_USER and SB_USER_PASSWORD.");
  process.exit(1);
}
const out = path.join(__dirname, "..", "debug-preset.local.json");
fs.writeFileSync(
  out,
  JSON.stringify({
    address,
    username: values.SB_USER,
    password: values.SB_USER_PASSWORD,
  }) + "\n",
  { mode: 0o600 },
);
fs.chmodSync(out, 0o600);
console.log(
  "Wrote debug-preset.local.json (not printed). Now: npm run build:debug && npm run deploy -- --debug",
);
