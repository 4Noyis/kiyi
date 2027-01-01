# Application updates

Kıyı 1.8.0 (build 28) uses the stable channel. If you opt in, Sparkle checks the [signed feed](https://github.com/4Noyis/kiyi/releases/latest/download/appcast.xml) on GitHub. A default local build without an update key omits Sparkle. Older previews carrying the `KiyiChannel` marker cannot use a release track. Rebuild in a fresh directory when switching between update-enabled and offline builds.

## Track selection

| Build | Source metadata | Build setting | Accepted updates |
| --- | --- | --- | --- |
| Private preview | `KiyiChannel` present | No Sparkle key or track | None |
| Stable | Neither marker present | Default, or `KIYI_UPDATE_TRACK=stable` | Untagged items from `appcast.xml` |
| Beta | Only `KiyiUpdateTrack=beta` | `KIYI_UPDATE_TRACK=beta` | Only `beta` items from `appcast-beta.xml` |

Keep the track fixed throughout build, packaging and feed generation. Taking part in a beta requires installing a separate beta build. There is no in-app channel switch. Sparkle normally includes untagged items for every channel, so the delegate also checks the selected item's channel before proceeding. The production app bundles Sparkle when built with the stable public key.

The existing production workflow publishes stable releases only. A future beta requires an independently reviewed release checkout and a separate signing environment. For example, short version 1.5 and build 20 produce `Kiyi-1.5-beta.20-arm64.zip` under tag `v1.5-beta.20`. The beta app reads the signed feed at `https://github.com/4Noyis/kiyi/releases/download/beta/appcast-beta.xml`. This reserved prerelease endpoint is not provisioned by this branch. After approval, publish the versioned beta archive first and verify it before updating the feed. Keep both beta releases and the feed alias out of GitHub's latest stable release.

## Signing and distribution

For a public release, configure the [Sparkle signing keys](https://sparkle-project.org/documentation/) separately from the Apple Developer ID certificate. Use the pinned Sparkle tools to create the EdDSA key pair on a trusted release machine. Keep a secure backup. The private signing key must never be stored in Git, uploaded with release assets or bundled in the app.

- Set the `production` environment variable `KIYI_UPDATE_PUBLIC_KEY` to the public key from Sparkle's `generate_keys` tool. The release build embeds it in the signed bundle.
- For the existing GitHub production workflow only, supply the private key from `generate_keys -x` as a protected `KIYI_UPDATE_PRIVATE_KEY` secret only for the appcast step. Use the exported base64 content, not its path.
- Keep `CFBundleVersion` increasing across releases. The stable release tag must be `v` followed by the exact short version, for example `v1.0`. Ensure the declared minimum system version matches the compiler deployment target.

The build pins [Sparkle 2.11.1](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.1) and checks the SHA-256 of the archive before extraction. A predownloaded copy can be selected with `KIYI_SPARKLE_ARCHIVE` and must match the same digest. The license is included in Resources.

For stable releases, after Developer ID signing and notarization, run `Tools/appcast.sh dist/Kiyi-1.8.0-arm64.zip` on the final ZIP. The tool creates a single-release appcast, verifies both the feed and archive signatures, and writes `dist/appcast.xml`. Publish the unmodified XML and original ZIP together on the latest public GitHub release. The stable feed URL is https://github.com/4Noyis/kiyi/releases/latest/download/appcast.xml. Drafts, prereleases, and private releases do not provide this public channel.

Sparkle asks for consent before scheduling automatic checks. Users may also opt into automatic downloads and installation. The updater requires a signed feed matching the bundle identifier and verifies the archive before extraction. A signing failure cannot expire. Losing the private key requires users to install a replacement build manually.

### Local Keychain signing

Use distinct Sparkle accounts named `4Noyis.kiyi.stable` and `4Noyis.kiyi.beta`. On the trusted release Mac, use the pinned `generate_keys --account <account>` tool once per track. Record the public fingerprints separately and plan a secure backup before public distribution. Use `generate_keys --account <account> -p` to retrieve the matching public key for `KIYI_UPDATE_PUBLIC_KEY`.

For a reviewed, notarized release ZIP, set `KIYI_SIGN_WITH_KEYCHAIN=1` when running `Tools/appcast.sh`. Leave `KIYI_UPDATE_PRIVATE_KEY` unset. The script selects the account from the validated track and checks its public key against the build configuration before signing. Apple Developer ID and Sparkle use different credentials. This local mode does not provision secrets in GitHub or publish a release.

## Validation

Run `./factory.sh` in a clean checkout, then `./Tools/test-sparkle.sh`. CI runs this test on a fresh macOS runner. It downloads the pinned dependency unless `KIYI_SPARKLE_ARCHIVE` is provided, uses temporary keys in memory, builds both tracks and checks actual archive and feed signatures. It also rejects a renamed beta archive and a modified feed. It never submits to Apple, starts Kıyı, installs a release or publishes a feed.

### Local installer integration

After building locally with `./factory.sh`, run `python3 Tools/test-upgrade.py` from a logged-in macOS desktop. This is a manual integration test. It opens temporary applications and runs Sparkle’s real installer. The test uses separate application identifiers, temporary signing keys and a server bound to 127.0.0.1. It never uses the release signing accounts.

The test replaces the app entry point in a scratch directory with a driver that requests and accepts a test update. It exercises the same channel delegate without starting Discord, the proxy or login items. For each track it independently compiles builds 19 and 20, verifies the archive transfer, compares installed files and symlinks with the target, and checks that the new binary launched with a retained preference. These are fixture build numbers. They do not reserve production versions.

### Developer ID upgrade rehearsal

Public CI runs only the offline checks for this rehearsal. Run `python3 Tests/signed_upgrade.py` to check all supported pairs and the release and controller metadata. With Swift installed this also tests the controller’s channel, build and exact URL checks. These checks use fixtures and do not install an update.

The full rehearsal requires separate approval and a private runner setup with a disposable, GitHub-hosted Apple silicon Mac. Prepare two complete notarized release ZIPs, the target’s signed appcast and trusted SHA-256 digests. Select the same pair for the probe and runner.

| Pair | Original app | Clean install and upgrade target |
| --- | --- | --- |
| `24-25` (default) | 1.5.3 (24) | 1.5.4 (25) |
| `25-26` | 1.5.4 (25) | 1.7.0 (26) |
| `26-28` | 1.7.0 (26) | 1.8.0 (28) |

Use the published 1.7.0 ZIP and the signed 1.8.0 release candidate for the 26-28 rehearsal. Build 27 was an offline preview. Preview and beta builds are ineligible. The runner requires a push event in the designated private repository, identified by its immutable ID. Never upload unpublished artifacts to a public workflow.

1. On the signing Mac, run `Tools/build-upgrade-probe.sh /path/to/verified/Kiyi.app 26-28` with the original build 26 and matching Developer ID. The controller must be signed by the same team as the installer helper to satisfy its macOS connection requirement.
2. Transfer `dist/Probe.zip` alongside the two release ZIPs and `appcast.xml`. Verify all four digests before extracting or running anything. Keep the private keys on the signing Mac. The runner requires no Apple or Sparkle signing credentials.
3. Only on the disposable runner, run `python3 Tools/test-signed-upgrade.py <verified-package-directory> 26-28`. For the original rehearsal use build 24 as the source and omit the pair on both commands.

Both apps retain the production bundle ID, signed stable feed settings and normal entry point. The external controller routes the expected release feed and ZIP to its own loopback server. It requires an untagged item with the selected target build and exact release URL. The release apps have no test-specific networking override.

The check first extracts and launches the target on a clean runner with proxy startup and update checks disabled. It then removes the temporary app and test preferences. The upgrade test verifies Apple signatures, Developer ID team continuity, tickets and Gatekeeper assessments, launches the original application, quits it, performs the update through Sparkle, compares the installed files with the signed target and launches the updated application. It checks the saved Light preference. The temporary controller handles consent and its own relaunch. The test launches Kıyı separately before and after replacement. Automatic checks and proxy startup are disabled in the runner account. This does not test a published feed, user interaction with the update prompt, a browser quarantine dialog or Discord.

Keep the workflow and unpublished assets temporary. Remove the draft and the test branch after the run. Do not place binaries or private credentials in the source tree.

Before production, verify a real upgrade with persistent release keys and notarized archives on a clean Mac. Check user consent, the installed build number, relaunch, login items and retained settings. Test each channel separately.

See [Sparkle publishing](https://sparkle-project.org/documentation/publishing/) and [configuration](https://sparkle-project.org/documentation/customization/) for operational guidance.

### Public release monitoring

Run `python3 Tools/verify-public-release.py` on macOS with Swift installed. The [read-only workflow](../.github/workflows/public-assets.yml) runs on Mondays at 08:37 UTC and can be dispatched manually on main after publication. It needs no signing credentials. Pull requests test the download logic with local fixtures and disposable keys.

The checker takes the stable version and SHA-256 from the [cask](../Casks/kiyi.rb) and checks them against the build and checksum in the release notes. It downloads the public ZIP, checksum and feed anonymously. It verifies the ZIP and feed signatures against the pinned stable public key and compares the latest feed byte for byte with the versioned one. It never launches or extracts the download.

If a check fails, compare the public assets and the reviewed pins before changing anything. Verify any key rotation independently. The check cannot roll back a release or replace the [distribution checks](distribution.md) for Developer ID and notarization.
