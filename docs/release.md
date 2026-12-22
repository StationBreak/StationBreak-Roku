# Releasing the Roku channel (#266)

Every merge to `main` is a release. `.github/workflows/semantic-release.yml` tags `vX.Y.Z` and publishes a GitHub release with notes (breaking is MAJOR, or MINOR while MAJOR is 0; `feat` is MINOR; anything else PATCH). The tag starts `release.yml`, which lints, packages and adds the zip to that release. The source keeps a placeholder version: the build takes it from the tag (`scripts/set-version.sh`), and CI checks the copies agree.

It needs a GitHub App that can create `v*` tags: variable `VERSION_BOT_APP_ID` and secret `VERSION_BOT_PRIVATE_KEY` of the environment `semantic-release`, limited to `main`. Until then no release is made. No release is made until a `v0.1.0` tag is pushed by hand.

## Shipping (the owner)
1. Sideload the zip from the release, or sign it on a device for the store. Nothing is sent to Roku by CI.
2. A pre-release is still a tag you push by hand (`vX.Y.Z-beta.N`); its release is a draft that you publish.

## Notes
- The zip is unsigned. A Roku store package is signed on a device with the developer's key; CI holds no key.
- `scripts/release-version.sh` and `scripts/release-common.sh` are Fire's, unchanged apart from comments; `scripts/release-version.test.sh` runs them against a throwaway repository (`bash scripts/release-version.test.sh`).
- Typed pull request titles (Conventional Commits) set the version: `.github/workflows/pr-title.yml` checks the PR title, and the squash commit takes it.
