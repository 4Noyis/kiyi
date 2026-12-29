# Contributing to Kıyı

Use English for code, comments, commit messages, documentation and issue reports. New interface strings belong in every supported language. See [translation guidelines](docs/localization.md) and [voluntary testing](docs/field-testing.md).

## Report a problem or request a feature

**GitHub issues are public and linked to your account.** For security concerns, follow [SECURITY.md](SECURITY.md) and [report a vulnerability privately](https://github.com/4Noyis/kiyi/security/advisories/new).

For normal bugs, use the bug report template. Include the Kıyı build, macOS version, chip family, selected profile and the smallest reproducible steps. For connection problems, the API and Gateway status codes are usually enough. Separate client startup, text and voice results.

For feature requests, use a fictional example to explain the problem and how you would know the change works.

Do not include account or server IDs, invitation links, usernames, device names, IP addresses, paths containing personal details, private keys, tokens, signing credentials, Discord messages, packet captures or unedited screenshots and logs.

## Make a change

1. Create a short-lived branch from `main` for one change.
2. Describe the expected behavior and add a regression test where feasible. Keep runtime changes separate from changes to signing or publishing.
3. Preserve upstream attribution and review the [dependency notes](docs/third-party.md) before editing vendored code.
4. Run the checks below. Include results, skipped checks and known limitations in the pull request.
5. Target the agreed development branch. Leave integration into `main`, repository visibility and publication to the owner.

## Local verification

Use a clean checkout with Xcode 26 or later and Python 3. The [README](README.md) lists build requirements. With no release credentials configured, run the following from the repository root.

```sh
./factory.sh
./Tools/test-package.sh
git diff --check
```

The factory checks engine arguments, loopback connectivity, profile behavior, launch guards, lifecycle, localizations and bundle signatures. Port 18748 must be free for the loopback tests. The packaging simulation uses mocked Apple tools and does not obtain a notarization ticket.

See the [preview verification notes](docs/recovery.md) for optional performance and live checks.

For interface changes, inspect all eight localizations in both appearance modes, with the panel collapsed and expanded. Check keyboard access, Reduce Motion and Reduce Transparency. For launch changes, use a test session with no live voice call. Verify that starting Kıyı leaves an existing session alone, a fresh Discord launch does not loop, and stopping Kıyı releases its listener. Distinguish simulated checks from live observations.

Never put credentials in test fixtures. If a change touches release signing, use disposable test material and document what was simulated. Review the [distribution checklist](docs/distribution.md).

## Community checks

Run `ruby Tests/issue_forms.rb`, `ruby -c Casks/kiyi.rb` and `ruby Tests/distribution_metadata.rb` for offline checks of the issue forms, release groups and pinned download. See the [release notes guide](docs/release-notes.md) and [Homebrew rehearsal](docs/homebrew.md) for the separate publication checks.
