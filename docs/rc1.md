# Kıyı 1.0 RC1 verification

Build 11 is a private Apple Silicon candidate with an ad hoc signature. It has no automatic update feed. Source changes start from `06987a1`. The candidate must stay out of the production signing and release workflows.

## Repeatable checks

Run these commands from the repository root on macOS with the build tools described in the [README](../README.md).

```sh
./factory.sh
./Tools/test-package.sh
git diff --check
```

The build uses a clean staging directory. Tests run on loopback port 18748. CI also checks the optional test programs without opening any apps or contacting Discord.

Two extra checks are available locally after the default build. The performance sample uses a disposable preferences domain and an isolated menu app with the proxy off. It needs a graphical session and port 18749. The live test uses port 18750 and sends the app's public, unauthenticated probes to Discord. It does not open Discord or join a voice channel.

```sh
python3 Tests/Bench.py
tmp=$(mktemp -d)
swiftc Sources/Engine.swift Tests/Live.swift -o "$tmp/live"
"$tmp/live"
```

## Local observations

Recorded on an Apple Silicon Mac running macOS 27.2.1. Results reflect a single device and network.

| Area | Observed behavior |
| --- | --- |
| Engine | Light and Power forwarded data both ways over SOCKS5 and HTTP CONNECT. A conflicting listener failed to bind. Normal stop and simulated parent loss released the port. |
| Lifecycle | Tests covered startup cancellation, crash handling, stale callbacks, fallback and cached profile selection, non-disruptive retest, and simulated login item permission failures. |
| Discord identity | The installed stable bundle and running client passed identity checks. Unrelated code was rejected. Existing, duplicate and recursive launches were covered by tests. |
| Live network | Both profiles returned API 200 and Gateway 101 in two runs. Neither code proves voice connectivity. |
| Real client | Launched the extracted candidate and opened the stable client via macOS Launch Services without proxy arguments. Observed one handoff after about 1.7 s and nine established local connections at the end of the sample. |
| Panel | Checked 28 localized strings per language. Rendered collapsed and expanded panels in both appearance modes in English and Turkish using simulated states. |
| Package | Verified the extracted arm64 bundle with strict code signature checks, all three license notices, channel metadata and the absence of Sparkle and update keys. |
| Release gates | Missing credentials, candidate inputs and stale metadata were rejected. Acceptance and rejection by Apple's notary service were simulated. |

The local engine took a median 8.9 ms to the first SOCKS handshake over 20 starts. A batch of 500 local handshakes took 55 ms. The engine's median RSS over 15 idle seconds was 1.8 MiB.

With the proxy off, the isolated menu app recorded a median RSS of 72.7 MiB and a peak of 79.6 MiB over 60 seconds. The 60 MiB RSS target remains open. The physical footprint reported separately by `vmmap` was 16.0M. RSS includes shared pages. Mean sampled CPU rounded to 0.00% for each idle process. These short samples do not establish long-term memory behavior or usage during a call.

## Manual voice confirmation

The tester reported that Discord voice chat worked without observed problems on the RC1 test network. This was a manual check on one network. The automated API and Gateway probes do not test voice.

## Remaining validation

- Confirm channels and two-way voice separately on additional test networks. Voice uses direct UDP.
- Run a 72-hour soak, sleep and wake cycles, network switching and older supported macOS device tests. Include accessibility and keyboard checks.
- Check the private security reporting route before public distribution.
- Follow the [distribution checklist](distribution.md) for a future production build with Developer ID, genuine notarization and signed update testing. Publication and integration into main require separate owner approval.
