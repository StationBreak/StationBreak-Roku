Implement issue #1 of this repo (text in docs/issues/, file starting with its number): "Scaffold, toolchain, CI and the reference checkout".
Follow CONVENTIONS.md (read-only in this chat) for everything.

Build, in this order, committing after each step:
1. `REFERENCE_COMMIT` containing `bcf13faa`, and `scripts/reference.sh` that clones
   https://github.com/StationBreak/stationbreaktv.git to `../stationbreaktv` (or fetches if present) and checks
   out that commit. Idempotent, `set -euo pipefail`.
2. A BrighterScript project: `package.json` (brighterscript, @rokucommunity/bslint, rooibos-roku), `bsconfig.json`
   building `src/` to `out/`, a `manifest`, a minimal `src/components/MainScene.xml` + `.bs` that shows the text
   "StationBreak", and `src/source/main.bs`.
3. `src/source/core/` with one file, `Version.bs`, exposing `CoreVersion() as string` returning "0.0.0".
4. A headless test path for `src/source/core/`: try `@rokucommunity/brs` first; if it cannot run the tests, try
   `brs-engine`. Use whichever runs reliably and write two lines in README.md saying which and why.
   Tests: one for `CoreVersion()`, and one that reads
   `../stationbreaktv/docs/rules-format/vectors/fnv1a64.json`, parses it and asserts it has at least one case.
5. npm scripts: `build`, `lint`, `test` (headless core tests), `package` (sideload zip). A `deploy` script reads
   the device address and dev password from an untracked `.env` (add `.env` to `.gitignore`; add `.env.example`
   with placeholder values only).
6. `.github/workflows/ci.yml`: on push and pull_request, Node LTS, `npm ci`, `scripts/reference.sh`, then
   `npm run lint`, `npm run build`, `npm test`. Pin actions to full commit SHAs.

Do not start any other issue. When done, list what you built and any choice you made that the issue left open.
