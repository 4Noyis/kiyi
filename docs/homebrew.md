# Homebrew cask rehearsal

[Casks/kiyi.rb](../Casks/kiyi.rb) is a candidate for a future tap. There is no tap installation command in this guide. Use the [published ZIP](install.md) for the current release.

The cask pins the versioned Apple silicon ZIP and SHA-256 from the [release notes](releases/1.7.0.md). It installs only `Kiyi.app` on macOS 14 or later. The app supports opt-in Sparkle updates. The cask does not launch Kıyı, configure a login item, alter system networking or delete user preferences. The private preview DMG has its own independent test tooling.

## Review a candidate

1. Verify the original notarized ZIP, sidecar, signed appcast and public downloads with the [distribution checklist](distribution.md). Compare the digest with GitHub's release asset and the reviewed notes.
2. Update the cask only for a published stable ZIP. Keep the exact versioned URL. Check the app bundle name, architecture and minimum OS against the archive.
3. Run the offline checks below. They parse the Ruby syntax and compare the download metadata with the matching release notes. They do not install an app or require a tap.

```sh
ruby -c Casks/kiyi.rb
ruby Tests/distribution_metadata.rb
```

## Isolated Homebrew check

After reviewing the cask, run `./Tools/test-stable-cask.sh` on Apple silicon with Homebrew 7 installed. Add `--audit` to include Homebrew’s cask audit, which can download extra Ruby dependencies. This opt-in check uses the network. It creates a temporary clone of the local Homebrew repository with its own prefix, cache, trust configuration and application directory. It trusts only the test cask from the local fixture tap.

The check fetches the published ZIP and runs two installation and removal cycles. Each pass checks the target path, bundle ID, version, quarantine attribute, code signature, Gatekeeper assessment and stapled ticket. A placeholder preferences file must survive both removals. The temporary tree is removed on exit. A non-standard prefix warning is expected in this isolated test.

This test does not launch the app, load actual user preferences or publish a tap. A standard Homebrew installation and first launch on a clean desktop still need a separate check.

## Disposable Mac checklist

After approval, use an isolated Apple silicon Mac with no other copy of Kıyı or active Discord session. Review the tap source before trusting it. Run Homebrew's cask audit and fetch checks for the qualified token. Confirm that the downloaded file matches the verified release ZIP. Install with normal quarantine and Gatekeeper protections. Record first launch, the installed version, and whether the login setting remains off by default. Quit the app and remove it through Homebrew. Verify that the app and listener are gone and preferences remain. Repeat installation and verify that the saved settings survive.

Record each result separately. A syntax check, metadata check or downloaded ZIP alone cannot qualify the installation and removal flow. See the [Homebrew Cask Cookbook](https://docs.brew.sh/Cask-Cookbook).
