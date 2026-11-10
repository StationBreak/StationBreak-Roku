// Sideload the built app to a Roku in developer mode.
// Run through `npm run deploy`, which loads .env (see .env.example) with node --env-file.
const fs = require("fs");
const path = require("path");
const { deploy } = require("roku-deploy");

const host = process.env.ROKU_DEVICE_IP;
const password = process.env.ROKU_DEV_PASSWORD;

if (!host || !password) {
  console.error(
    "Set ROKU_DEVICE_IP and ROKU_DEV_PASSWORD in .env (copy .env.example).",
  );
  process.exit(1);
}

const root = path.resolve(__dirname, "..");
const staging = path.join(root, "out", ".roku-deploy-staging");

if (!fs.existsSync(path.join(staging, "manifest"))) {
  console.error("Nothing built yet. Run `npm run build` first.");
  process.exit(1);
}

console.log(`Deploying to ${host}...`);

deploy({
  host,
  password,
  rootDir: staging,
  // roku-deploy's default staging folder is the one bsc builds into (rootDir), and it empties its staging folder
  // before zipping. Use a separate one.
  stagingDir: path.join(root, "out", "deploy-staging"),
  // roku-deploy would read bsconfig.json and match its .bs globs against the transpiled output, leaving every .brs out.
  files: ["manifest", "source/**/*.*", "components/**/*.*"],
  outDir: path.join(root, "out", "deploy"),
  deleteInstalledChannel: true,
})
  .then(() => console.log("Deployed."))
  .catch((error) => {
    // Never print the password; roku-deploy errors do not include it.
    console.error(`Deploy failed: ${error.message}`);
    process.exit(1);
  });
