# Distribution

## 1.8.0 release files

Build 28 targets Apple silicon. The distribution set consists of `Kiyi-1.8.0-arm64.zip`, its SHA-256 file and the signed `appcast.xml`. See [install](install.md) and [updates](updates.md). Local checks use the signed files without making the stable channel public. A new build requires fresh signatures, checksums and a matching feed. Prepare the site update offline. After publication, verify the public files and review the private site workflow’s update package before merging its changes.

The DMG and cask sections below apply only to earlier preview checkouts with a `KiyiChannel` marker.

## Development builds

The macOS checks workflow runs `./factory.sh` on pushes to `feature/v*` and `main` and on pull requests targeting `main`. It needs no signing secrets. The locally signed build is intended for testing. It does not enroll users in an update channel.

## Local preview disk image

After `./factory.sh`, run `./Tools/preview-dmg.sh` on an Apple silicon Mac with a preview checkout. The script stages a copy of the verified app beside an Applications link, creates a compressed DMG and verifies its checksum. It attaches the image read-only, checks the app signature and files against the original, then ejects the image. The DMG and SHA-256 file are written to `dist/`.

This verifies local packaging only. The app retains its ad hoc signature. The image is unsigned and neither the preview app nor the image is notarized. No signing identity, Apple submission, hosted download or update feed is involved. A production DMG still requires separate signing, notarization, stapling and clean-device checks.

CI runs `./Tools/test-preview-dmg.sh` with disposable metadata to check rejection of stale or production inputs. The mounted-image test is local.

## Private Developer ID preview

The private workflow is manual. It never creates a release, configures an updater or modifies the original app. Use a reviewed build from `./factory.sh` with its matching source plist. Keep the identity, Keychain profile, receipts and artifacts outside version control.

1. Set `KIYI_TEAM_ID` and `KIYI_SIGNING_ID` to the team and the Developer ID Application certificate fingerprint. Run `./Tools/notarize-preview.sh prepare`. It stages a copy under `dist/private-*`, signs the nested engine and app with hardened runtime, builds the image, and signs and verifies the DMG. Apple supplies secure timestamps.
2. Set `KIYI_NOTARY_PROFILE` to an existing notarytool Keychain profile. With approval to send the disk image to Apple, run `./Tools/notarize-preview.sh submit` once. Keep the staging directory. If the response is interrupted, check the profile’s submission history before taking further action.
3. Run `./Tools/notarize-preview.sh finish` to check the receipt, status and submitted digest. While a request is pending, repeat only this step later. An accepted submission permits stapling, ticket validation and Gatekeeper assessment. Distribute only the verified `*-notarized-arm64.dmg` with its final `.sha256` from `dist/`. The checksum changes after stapling.
4. On a separate test Mac, verify installation from a quarantined download, first launch, replacement and removal before any public release. Local validation alone does not cover these steps.

### Local installation rehearsal

With the expected team configured, run `python3 Tools/test-preview-install.py dist <trusted-dmg-sha256>`. This uses a temporary Applications folder, marks disposable copies as quarantined, checks signatures and Gatekeeper after ejection, repeats the same-build installation and removes the test copy. The test separately staples the existing app ticket to a copy, checks the extracted ZIP using `syspolicy_check distribution` and compares the signed files. Add `--export` to save that ZIP and its own digest. This step contacts Apple for the existing ticket. It does not resubmit the app or change the DMG.

The test never launches the app. A clean Mac and a genuine browser download are still required to exercise first launch and offline behavior.

### Local Homebrew cask

With `KIYI_TEAM_ID` still set, run `python3 Tools/preview_cask.py` or pass the directory containing the final DMG and its checksum. The tool checks the signed image, stapled ticket, app identity, version, architecture and Gatekeeper decisions. It mounts the image read-only and ejects it after inspection.

The generated `Casks/kiyi-preview.rb` references a machine-local file URL. Keep it private and regenerate it after moving the image. The script refuses to overwrite an existing definition. It does not install Kıyı, add a tap or publish a cask. A public cask needs an approved stable release with a permanent download URL and a verified checksum.

Run `./Tools/test-notarize-preview.sh` for offline fixture tests. Set `KIYI_TEST_HOMEBREW=1` to also parse the fixture with a local Homebrew installation. See [Apple’s custom notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) and the [Homebrew Cask Cookbook](https://docs.brew.sh/Cask-Cookbook).

## Preview isolation

A preview carries a `KiyiChannel` key in `Info.plist`, for example `RC1`. It can run local checks without Apple credentials. Any presence of this key, even an empty value, blocks production updater configuration, signing, appcast generation and publication. The release tools compare the source and app bundle identifiers, versions and minimum system versions. The CI script `Tools/test-package.sh` runs offline against disposable app copies, tests these guards, and simulates accepted and rejected notary responses. Simulated success does not confer a Developer ID signature or Apple notarization.

## Production prerequisites

Publishing is separate from a merge. The release workflow only accepts a manual dispatch from the current, approved commit of the public `4Noyis/kiyi` default branch `main`. The workflow cannot merge code or change visibility through its defined steps. It only runs on manual dispatch. A maintainer with the required access must approve the release.

Configure a GitHub environment named `production`. Restrict deployments to `main`, add a required reviewer and prevent self-review. Configure these **environment variables**:

| Name | Value |
| --- | --- |
| `KIYI_DEVELOPER_ID` | Full Developer ID Application certificate name, including the team ID |
| `KIYI_UPDATE_PUBLIC_KEY` | Sparkle EdDSA public key for this update channel |

Configure these **environment secrets**:

| Name | Value |
| --- | --- |
| `KIYI_P12_BASE64` | Base64 of the password-protected Developer ID Application PKCS#12 export with private key |
| `KIYI_P12_PASSWORD` | Password for that export |
| `KIYI_ASC_KEY_BASE64` | Base64 of the App Store Connect team API key file |
| `KIYI_ASC_KEY_ID` | Team API key ID |
| `KIYI_ASC_ISSUER_ID` | Issuer UUID |
| `KIYI_UPDATE_PRIVATE_KEY` | Sparkle EdDSA private key, supplied only to the appcast step |

Keep signing material outside the repository, including example files and logs. Protect the Sparkle key pair across releases. Verify the app bundle identifier, Developer ID team, feed URL and key before the first public release.

## Verify an existing signed release

For [1.8.0](releases/1.8.0.md), preserve the exact ZIP tested on macOS, its checksum and the signed appcast. Compare the application sources, resources, bundled dependencies and build scripts with the original build inputs before tagging a release. The workflow below creates new binaries and signatures. A fresh build requires a new checksum and another review.

On macOS, put only those three files in a dedicated folder. Set `KIYI_UPDATE_PUBLIC_KEY` to the trusted stable public key from a separate record. Use the signing team ID from the maintainer's account. The verifier uses the checksum in the reviewed installation guide. It does not start the app or need the private key.

```sh
python3 Tools/verify-staged-release.py "$RELEASE_DIR" --team "$KIYI_TEAM_ID"
```

After release approval, verify the tag target and publish the three reviewed files together as the latest stable GitHub release. Use the reviewed [release notes](releases/1.8.0.md). Before enabling the website download, run the following check with the same trusted inputs.

```sh
python3 Tools/verify-staged-release.py "$RELEASE_DIR" --team "$KIYI_TEAM_ID" --check-public
```

This repeats the local checks and compares the ZIP, SHA-256 file, versioned feed and latest feed byte for byte over anonymous HTTPS. The command has no publishing step. If a public asset differs, keep the download closed and investigate. Never edit a signed feed or move a published tag.

## Release procedure for a fresh build

1. Prepare a separately reviewed stable commit. Remove the preview channel marker from the source only when promoting a release, set the final short version, and increase the build number beyond every preview and previous stable build. Rebuild from a clean checkout. Verify the macOS checks for the approved commit and perform a launch and update test on a clean Mac. Ensure the repo is public only after owner approval.
2. In Actions, select **Publish notarized macOS release**, choose `main` and supply its full approved SHA and version tag such as `v1.0`. Review the environment approval prompt. The workflow checks the public repository and branch tip again before publication.
3. The ephemeral Apple Silicon runner builds with the public update key and imports the Developer ID into a temporary keychain. `Tools/package.sh` signs a copy of the app, submits it to Apple, checks acceptance, staples the ticket and verifies the final archive. The Sparkle feed is signed separately. A missing identity, rejected notarization, failed check or existing tag stops publication.
4. Verify the release ZIP, SHA-256 file and `appcast.xml` on GitHub. The appcast is served by the latest release. Only dispatch for the intended latest stable version. If publishing fails after tag creation, inspect the tag target and any draft release before taking recovery steps. Never force-move a published tag.

The archive targets Apple Silicon. To verify after download, run `shasum -a 256 -c Kiyi-1.8.0-arm64.zip.sha256` from the download directory, extract the ZIP, and run `xcrun stapler validate Kiyi.app` and `spctl --assess --type execute --verbose Kiyi.app`.

## Local packaging for a maintainer

Start with a clean, update-enabled build. Use an existing Keychain Developer ID and notarytool profile. Set `KIYI_UPDATE_PUBLIC_KEY`, `KIYI_DEVELOPER_ID` and `KIYI_NOTARY_PROFILE`. Optionally set `KIYI_SIGNING_KEYCHAIN` for a custom notarytool keychain. Run `./factory.sh` followed by `./Tools/package.sh`. The latter submits the app to Apple and places the stapled ZIP and checksum in `dist/`. It does not upload a GitHub release. The production workflow additionally runs `Tools/appcast.sh` on that ZIP.

See [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), [Sparkle manual signing](https://sparkle-project.org/documentation/sandboxing/), and [GitHub's Apple signing guidance](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications).

## Legacy private download preview

The [website](https://kiyi.dev/) and [guide](https://kiyi.dev/docs) are maintained separately. The application builds independently. Its README illustrations use the artwork in `docs/images/source/` and can be regenerated with `python3 Tools/generate-covers.py`.

To test a private download, use the trusted `Kiyi-Site.zip` and matching `Kiyi-Docs.html` generated by the site repository. Put them in a private folder beside the preview DMG and its checksum. Set `KIYI_TEAM_ID` and run `python3 Tools/link_preview.py --output <folder> --notarized-dmg-sha256 <trusted-digest>`. For the older preview ZIP, use `--sha256 <trusted-digest>` instead. The tool writes a local `Kiyi-Website.html` and leaves the site archive unchanged. Omit both flags to restore the original page. Never publish the local copy.
