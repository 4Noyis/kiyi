# Reporting a security concern

Do not describe a vulnerability in a normal issue, pull request, commit message or public forum.

Use [Report a vulnerability](https://github.com/4Noyis/kiyi/security/advisories/new) in the **Security** tab to submit a private report. If the form is unavailable, email [security@kiyi.dev](mailto:security@kiyi.dev) privately. Keep the subject brief and omit sensitive details.

## Include only what is needed

- Affected version or commit, macOS version and chip family.
- A short description of the impact, conditions and expected behavior.
- A minimal reproduction using synthetic data on a Mac you control.
- Any workaround you have verified.

Exclude account and device identifiers, access tokens, session cookies, signed URLs, private keys, signing credentials, unredacted logs, screenshots of conversations and packet captures. If credentials may have been exposed, revoke or rotate them through the appropriate provider. Never send the credentials as evidence.

For Kıyı 1.7.0 (build 26), you can compare the [ZIP checksum](docs/install.md) before extraction. The app inside carries a Developer ID signature and an Apple notarization ticket. Keep Gatekeeper enabled. Report unexpected downloads, changes to system network settings, unrequested app restarts, or a listener exposed beyond loopback. Review the [privacy and network scope](PRIVACY.md) for expected behavior.
