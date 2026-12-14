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

// A staging folder built with the debug sign-in allowance (scripts/build.js leaves a marker) is sideloaded only on purpose:
// `npm run deploy -- --debug` or SB_DEPLOY_DEBUG=1 (docs/debug-signin.md). The messages are fixed text.
if (fs.existsSync(path.join(staging, ".debug-signin"))) {
  if (process.argv.includes("--debug") || process.env.SB_DEPLOY_DEBUG === "1") {
    console.warn(
      "WARNING: this is a DEBUG sign-in build (password sign-in to a private IP test server). Throwaway server and credentials only.",
    );
  } else {
    console.error(
      "Refusing to deploy a debug sign-in build. Rebuild with `npm run build`, or pass --debug (npm run deploy -- --debug) to deploy it on purpose.",
    );
    process.exit(1);
  }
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
  // debug-preset.json exists only in a debug build (scripts/build.js), which this script deploys only with --debug.
  files: [
    "manifest",
    "source/**/*.*",
    "components/**/*.*",
    "images/**/*",
    "fonts/**/*",
    "debug-preset.json",
  ],
  outDir: path.join(root, "out", "deploy"),
  deleteInstalledChannel: true,
  // The package can hold the debug sign-in preset (a throwaway password): keep no copy of it on disk after the upload.
  retainDeploymentArchive: false,
})
  .then(() => console.log("Deployed."))
  .catch((error) => {
    // Never print the password; roku-deploy errors do not include it.
    console.error(`Deploy failed: ${error.message}`);
    process.exit(1);
  });
