# Fire TV parity: screens and look

Fire TV (`StationBreak/stationbreaktv`) is the reference for screens, flow, look and storage. Rules and engine parity is covered by the golden vectors and is out of scope here until the rules catch-up (#256). Rows are every file under `feature/*/src/main/**` whose name ends in `Screen.kt`, `Sheet.kt`, `Dialog.kt`, `Panel.kt`, `Overlay.kt` or `Banner.kt`, plus the named screen-level extras `TrustPrompt.kt`, `CollectionsRow.kt`, `TransportStrip.kt` and `Slates.kt`, plus the look sources (`BrandColors.kt`, the font folder, the `stan-*` and `screen-*` art globs). Fire paths are relative to its repo root.

Status: `matched`, `partial`, `missing` (Fire has it, Roku does not), `not-on-roku` (reason in the Issue cell). Checked at is the Fire `origin/main` commit.

| Fire file | Roku file | Status | Checked at | Issue |
| --- | --- | --- | --- | --- |
| `feature/channels/src/main/kotlin/tv/stationbreak/feature/channels/builder/ui/EditSheet.kt` | - | missing | `0f993432` | #67 |
| `feature/channels/src/main/kotlin/tv/stationbreak/feature/channels/ui/ChannelPropertiesSheet.kt` | `src/source/ui/ChannelsModel.bs` | partial | `0f993432` | #270 |
| `feature/channels/src/main/kotlin/tv/stationbreak/feature/channels/ui/ChannelsScreen.kt` | `src/components/ChannelsOverlay.bs`, `src/source/ui/ChannelsModel.bs` | partial | `0f993432` | #67 |
| `feature/guide/src/main/kotlin/tv/stationbreak/feature/guide/ui/GuideChannelPanel.kt` | `src/components/GuideOverlay.bs` | partial | `0f993432` | #269 |
| `feature/guide/src/main/kotlin/tv/stationbreak/feature/guide/ui/GuidePanel.kt` | `src/components/InfoPanel.bs`, `src/source/ui/InfoPanel.bs` | partial | `0f993432` | #269 |
| `feature/guide/src/main/kotlin/tv/stationbreak/feature/guide/ui/GuideScreen.kt` | `src/components/GuideOverlay.bs`, `src/source/ui/GuideModel.bs` | partial | `0f993432` | #269 |
| `feature/guide/src/main/kotlin/tv/stationbreak/feature/guide/ui/GuideSettingsSheet.kt` | `src/components/GuideOverlay.bs` (the menu sheet only) | partial | `0f993432` | #264 |
| `feature/guide/src/main/kotlin/tv/stationbreak/feature/guide/ui/GuideTopPanel.kt` | `src/components/GuideOverlay.bs` | partial | `0f993432` | #269 |
| `feature/guide/src/main/kotlin/tv/stationbreak/feature/guide/ui/HoursScreen.kt` | - | missing | `0f993432` | #264 |
| `feature/live/src/main/kotlin/tv/stationbreak/feature/live/Screen.kt` | `src/components/LiveScene.bs` | not-on-roku | `0f993432` | state holder, not a view; Roku keeps it in LiveScene |
| `feature/live/src/main/kotlin/tv/stationbreak/feature/live/ui/CableBanner.kt` | `src/components/ChannelBanner.bs` | partial | `0f993432` | #269 |
| `feature/live/src/main/kotlin/tv/stationbreak/feature/live/ui/LiveScreen.kt` | `src/components/LiveScene.bs`, `src/components/LiveScene.xml` | partial | `0f993432` | #261 |
| `feature/live/src/main/kotlin/tv/stationbreak/feature/live/ui/StanScreen.kt` | `src/source/ui/StanScreens.bs`, `src/components/StanArt.bs` | partial | `0f993432` | #261 |
| `feature/live/src/main/kotlin/tv/stationbreak/feature/live/ui/Slates.kt` | `src/components/LiveStandIn.bs` | partial | `0f993432` | #261 |
| `feature/live/src/main/kotlin/tv/stationbreak/feature/live/ui/TransportStrip.kt` | `src/components/TransportStrip.bs`, `src/components/LiveScene.bs` | partial | `0f993432` | #269 (not checked on a device) |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/firstsync/FirstSyncScreen.kt` | `src/source/ui/SyncScreen.bs`, `src/components/LiveScene.bs` | partial | `0f993432` | #261 |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/launch/LaunchScreen.kt` | `src/source/main.bs` | partial | `0f993432` | #262 |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/libraries/CollectionsRow.kt` | `src/components/LibraryPickerScene.bs`, `src/source/ui/LibraryPicker.bs` | partial | `0f993432` | #263 |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/libraries/LibrariesScreen.kt` | `src/components/LibraryPickerScene.bs`, `src/source/ui/LibraryPicker.bs` | partial | `0f993432` | #263 |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/libraries/SignedInScreen.kt` | `src/components/SignedInScene.bs`, `src/source/ui/SignedInCopy.bs` | partial | `0f993432` | #262 |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/server/CleartextDialog.kt` | `src/components/SignInScene.bs`, `src/source/ui/ServerFoundCopy.bs` | partial | `2bb2001c` | #262 |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/server/ServerScreen.kt` | `src/components/SignInScene.bs`, `src/source/ui/ServerFoundCopy.bs` | partial | `0f993432` | #262 |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/signin/SignInScreen.kt` | `src/components/SignInScene.bs`, `src/source/ui/QuickConnectCopy.bs` | partial | `0f993432` | #262 |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/trust/TrustPrompt.kt` | - | not-on-roku | `2bb2001c` | docs/certificate-trust.md |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/trust/TrustScreen.kt` | - | not-on-roku | `2bb2001c` | docs/certificate-trust.md |
| `feature/onboarding/src/main/kotlin/tv/stationbreak/feature/onboarding/welcome/WelcomeScreen.kt` | `src/components/SignInScene.bs`, `src/source/ui/WelcomeCopy.bs` | partial | `2bb2001c` | #262 |
| `feature/settings/src/main/kotlin/tv/stationbreak/feature/settings/ui/LibrariesSettingsScreen.kt` | `src/components/LibraryPickerScene.bs` | partial | `0f993432` | #263 |
| `core/ui/src/main/kotlin/tv/stationbreak/core/ui/BrandColors.kt` | `src/source/ui/BrandColors.bs` | matched | `0f993432` | - |
| `core/ui/src/main/res/font/` | `src/fonts/` | matched | `0f993432` | - |
| `art/brand/stan-*.svg` | `src/components/StanArtHost.bs`, `src/images/art/` | partial | `9bac16f6` | #261 |
| `art/brand/screen-*.svg` | `src/components/StanArt.bs`, `src/images/stan/` | partial | `0f993432` | #261 |
