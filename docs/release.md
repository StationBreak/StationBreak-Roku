# Releasing the Roku channel (#266)

As Fire: the version follows SemVer, decided by the Conventional Commits since the last FINAL release (a breaking change is MAJOR, or MINOR while MAJOR is 0; `feat` is MINOR; anything else PATCH). Pre-releases (`-alpha.N`, `-beta.N`, `-rc.N`, N 0 to 29) do not move that base.

## Cut a release (the owner)
1. On main, set the version to the tag's MAJOR.MINOR.PATCH in BOTH `src/manifest` (`major_version`, `minor_version`, `build_version`) and `package.json`. `release.yml` fails the tag when they differ.
2. Tag the main commit `vX.Y.Z` (or `vX.Y.Z-beta.N` and so on) and push the tag. Only the owner can push `v*` tags (a tag ruleset; set it in the repository's settings).
3. `release.yml` checks the tag, that it is on main, that it is not below what the commits call for (`scripts/release-version.sh`), and the versions; then lints, packages (`npm run package`) and makes a DRAFT GitHub release with the zip and generated notes. A tag with a stage is marked a pre-release.
4. The owner reads the notes, publishes the draft, and sideloads the zip or signs it on a device for the store. Nothing is sent to Roku by CI.

## Notes
- The zip is unsigned. A Roku store package is signed on a device with the developer's key; CI holds no key.
- `main` carries its version in `version.txt`, `src/manifest` and `package.json`; a bot raises all of them after every merge (`.github/workflows/version-bump.yml`, `scripts/version-bump.sh`: breaking is MAJOR, or MINOR while MAJOR is 0; `feat` is MINOR; anything else PATCH), and CI checks they agree. Tag the commit that carries the version you want.
- `scripts/release-version.sh` and `scripts/release-common.sh` are Fire's, unchanged apart from comments; `scripts/release-version.test.sh` runs them against a throwaway repository (`bash scripts/release-version.test.sh`).
- Typed pull request titles (Conventional Commits) are what make the check meaningful: `.github/workflows/pr-title.yml` checks the PR title, and the squash commit takes it.
