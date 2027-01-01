# Dependency review

Review upstream releases and advisories before each release and when a dependency changes. Track the current revision, proposed revision, security impact, notice changes and test results in the review. This repository has no scheduled dependency updater.

| Component | Evidence in this checkout | Review on update |
| --- | --- | --- |
| ByeDPI and kavl | [Revision and notices](third-party.md), [engine inputs](../Tools/build-engine.sh), [vendored license](../Vendor/byedpi/LICENSE) and [kavl header](../Vendor/byedpi/kavl.h) | Compare the full upstream tree with the local snapshot, account for local changes and inspect new files for additional notices. The current snapshot has a documented whitespace edit. |
| Sparkle | [Archive and SHA-256](../Tools/update-dependency.sh), [conditional packaging](../Tools/update-build.sh) and [update policy](updates.md) | Verify the release source and digest independently. Inspect the complete upstream LICENSE, including embedded components. Exercise both update tracks with disposable keys. |
| GitHub Actions | [CI](../.github/workflows/ci.yml), [community](../.github/workflows/community.yml), [public assets](../.github/workflows/public-assets.yml) and [release](../.github/workflows/release.yml) | Review the checkout commit and permissions together across workflows. The workflow in the vendored directory belongs to upstream. |

## Offline checks

Run from the repository root. The second command expects an existing offline preview from `./factory.sh`.

```sh
python3 Tests/dependencies.py
python3 Tests/dependencies.py --app Kiyi.app
```

The [check](../Tests/dependencies.py) compares the recorded ByeDPI revision to the notice, fingerprints vendored C files, headers and LICENSE files by relative path and content, compares the Sparkle archive pin to the download script and documentation, and checks for a shared full checkout commit. It reads the current script and workflow formats. It cannot detect newer upstream releases or establish provenance.

For a build containing Sparkle, supply the complete LICENSE from the independently verified archive.

```sh
python3 Tests/dependencies.py --app "$app" --sparkle-license "$extracted/LICENSE"
```

The bundle check compares each expected notice byte for byte. Missing, empty or modified notices fail. Keep the full header notice for kavl and the entire upstream file for Sparkle.

After reviewing changes, update the relevant pins in the check and build inputs together with [third-party notices](third-party.md) and the update guide. A changed engine fingerprint prints the new local digest for review. Run the offline checks again, rebuild and rerun the bundle check. Run `./Tools/test-sparkle.sh` separately for update-enabled builds. It may download the pinned archive and compares the notices for both stable and beta builds.
