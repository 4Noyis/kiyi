# Kıyı 1.0 RC2 verification

Build 13 is a private candidate based on the RC1 merge. It retains the same menu and network settings.

## Discord startup during Retest

Previously a new Discord launch could arrive while a manual test was running. A second timing issue could interrupt the handoff between the graceful quit request and relaunch.

- A new launch waits for pending connectivity checks within the existing startup deadline. A failed test leaves the client alone.
- Once a handoff begins, repeated Retest requests are collected and run once after the handoff ends.
- Stop cancels pending work. A callback from an earlier session cannot release a new session's handoff.

The lifecycle checks in `./factory.sh` use substitute processes, disposable preferences and simulated probe results. They do not close an installed Discord client.

## Offline endurance test

The default build exercises three rounds per profile. For a longer run, start in the repository root after a successful build. The default build uses port 18748. Timed runs use port 18751 to allow builds to run concurrently.

```sh
set -o pipefail
tmp=$(mktemp -d)
swiftc Sources/Engine.swift Tests/main.swift -o "$tmp/args"
"$tmp/args" | python3 Tests/check.py Kiyi.app/Contents/MacOS/ciadpi --soak-seconds 60
```

The duration is split equally between Light and Power. Two persistent tunnels carry sequenced binary data in both directions while new SOCKS5 and HTTP CONNECT tunnels open and close. The test also checks a port conflict, shutdown and loss of the parent process. All traffic stays on loopback.

For a 72-hour engine run, use `--soak-seconds 259200`. Each profile then runs for 36 hours. This test does not exercise the menu app, external network changes or Discord voice.

## Local results

The build and offline suite passed on Apple Silicon running macOS 27.2.1. The build 13 timed test completed 118 rounds per profile in 60 seconds with no data mismatches. The public API returned HTTP 200 and the Gateway returned HTTP 101 on both profiles. The extracted ZIP passed strict ad hoc signature verification. Packaging tests simulated Apple notarization.

## Desktop and recovery checks

The first real-client test exposed a bug in build 12. Closing Discord after ten seconds and reopening it one second later produced no proxy connections. The 20-second loop guard had suppressed the new launch. Reopening after the window elapsed restored connectivity.

Build 13 consumes the expected managed client notification once. A separately reported launcher can precede the versioned client. Duplicate process events remain suppressed. To bound unexpected restart loops, the gate stops initiating restarts after three managed starts in a rolling 20-second window.

| Scenario on the test Mac | Result |
| --- | --- |
| Normal open with the packaged app | One proxied process after about 1.3 seconds, seven connections at sampling time. |
| Graceful quit after ten seconds, reopen one second later | One proxied process after about 1.3 seconds, eight connections at the end of a 25-second observation. |
| Open during Retest | A temporary harness using the same session and relay sources started both real checks and opened Discord. One proxied client, nine connections, API 200 and Gateway 101. |
| Discord voice chat | The tester confirmed working voice on build 13 with no observed problems on this network. This was a manual check. |
| Network loss followed by Retest | Simulated probes recovered on the same engine and profile. No system network settings changed. |

Connection counts are observations from one Mac. They do not verify channel contents, authentication or voice. The 72-hour offline endurance run started separately. The result is pending.

## Remaining checks

Use the [local performance and live probe commands](rc1.md#repeatable-checks) to repeat the baseline. Repeat the desktop and voice checks across real sleep and wake cycles and a network change. Record results separately from simulated checks.

Keep the [production distribution gates](distribution.md) closed during private testing.
