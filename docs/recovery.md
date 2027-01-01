# Recovery and stability testing

Use isolated working directories for different builds. Installed versions share a preferences domain and listener port. Never replace an app being measured during a run.

## What triggers a check

- While started, Kıyı observes sleep and wake through NSWorkspace and path changes through NWPathMonitor. There is no periodic polling. Sleep or an unsatisfied path suspends probes.
- A wake or path change normally starts a new API and Gateway check after 1.5 seconds of quiet. A change during a check cancels the current request and discards both results. The next pair starts after the quiet period, without waiting for the previous route to time out. When the path changes during startup or Discord handoff, checks wait for both the operation and the remaining quiet time to finish.
- A failed check can retry twice, after 3 and 10 seconds. Manual retest or another path event resets that budget. An established session keeps the same engine and profile. Auto can still try the other profile during initial startup.
- If an engine that previously passed both checks exits, Kıyı tries to relaunch the engine after 1, 3 and 10 seconds, with at most three attempts per rolling minute. A failed initial launch gets no automatic restart. Stop cancels pending work and unregisters observers.
- Existing Discord processes are left alone during recovery. The client may have to reconnect after a network outage or an engine exit. Successful probes do not establish voice or signed-in session health.

## Reproduce

Run `./factory.sh` and `./Tools/test-package.sh` from a clean checkout. The offline suite covers sleep and wake notifications, path loss and return, a burst of 15 events, changes during probes, handoff deferral, retry exhaustion, engine exits and cancellation. The packaging suite uses mock Apple tools.

The following optional checks use a temporary executable directory. The [benchmark](performance.md) launches a disposable menu app with its proxy disabled and tests a separate local engine on port 18749. The last two executables contact Discord's public endpoints on the current network, using local proxy ports 18750 and 18752. No installed Discord client is needed.

```bash
python3 Tests/Bench.py
out=$(mktemp -d)
swiftc Sources/Engine.swift Tests/Live.swift -o "$out/live"
"$out/live"
swiftc Sources/{Engine,Diagnostics,Alerts,Session,Startup,Routing,DiscordRelay,Connectivity}.swift Tests/LiveRecovery.swift -o "$out/recovery"
"$out/recovery"
```

## 1.6 preview (build 26)

The offline recovery suite holds the API and Gateway probes separately. It switches paths twice while each fixture is blocked, checks that the old process exits, and requires exactly one fresh pair on the original engine. This is a simulation. Test a physical network switch and sleep separately using the [field checklist](field-testing.md).

For a 72-hour local engine run, build with `./factory.sh` and use the following commands. Port 18754 keeps this run separate from an older endurance test on port 18751. Set the duration to 6 seconds for a smoke test.

```sh
soak=$(mktemp -d)
swiftc Sources/Engine.swift Tests/main.swift -o "$soak/args"
"$soak/args" | python3 -u Tests/check.py Kiyi.app/Contents/MacOS/ciadpi --soak-seconds 259200 --soak-port 18754
```

Timed tests copy the engine into a private temporary directory before starting Light. Both phases use that copy and log its SHA-256. A change to the copy during a phase fails the run. Check the two digests against the intended executable with `shasum -a 256 Kiyi.app/Contents/MacOS/ciadpi` before rebuilding. Run `python3 Tests/soak_fixture.py` for the offline replacement and tampering tests.

Allow 36 hours per profile. Record the commit, build and exit status with the log. A partial log or a run on another build cannot establish a pass. This test exercises local traffic only. It does not measure app memory, battery life, network transitions or voice.

### Optional field observation

Use the recovery executable from [Reproduce](#reproduce). Without arguments, it runs the original simulated sleep and wake check. Use `--self-test` for offline event accounting, or `--retest` to include the extra manual diagnostics in the simulated check.

Run `"$out/recovery" --observe-seconds 86400` to observe natural events for up to one day. The test uses a disposable Light session, loopback port 18752 and the real workspace notification center. It contacts the public API and Gateway during startup and recovery. It never launches Discord, changes the network, requests sleep or prevents sleep. The elapsed-time deadline includes system sleep. If the Mac sleeps through the deadline, cleanup runs when it wakes.

The observer establishes a healthy baseline before counting events. A listener query has a three-second timeout. A terminal session failure or a detected change to the listener ends observation early. The observer logs event categories, HTTP status codes and counters. The engine’s output streams are discarded because error messages can include destinations. It checks that the original listener is still present without writing process IDs. A recovery counts only after a successful probe pair. Bursts of path changes can produce one result. A zero count means the scenario was untested. Path notifications do not identify Wi-Fi, Ethernet or hotspot transitions. Record the actual transition and check voice separately. An engine replacement, an unresolved transition or an unhealthy final state fails the observation.

## Build 14 baseline on macOS 27.2.1, Apple Silicon

Both Light and Power returned API 200 and Gateway 101. With Light, the same listener PID served a successful pair before and after simulated sleep and wake. The test sends notifications through an isolated notification center. It leaves the Mac's actual power and network state unchanged.

| Sample | Result |
| --- | --- |
| AppKit finished launching, proxy off | 430.4 ms, one launch |
| Engine to first SOCKS5 handshake | 9.4 ms median over 20 starts |
| 500 local handshakes | 79 ms total |
| Menu app idle for 60 s, proxy off | 0.020% of one core, 16.7 MiB median physical footprint, 74.1 MiB median RSS |
| Engine idle for 15 s | 0.000% of one core at measured precision, 1.2 MiB median physical footprint, 1.8 MiB median RSS |

Launch timing ends at AppKit initialization. Time to pass the network checks is separate. The system logged a sandbox extension warning when launching the disposable copy. Launch and resource sampling completed. RSS includes shared pages and exceeded the original 60 MB goal. Keep reporting both metrics. Idle samples do not establish battery use or performance under sustained traffic.

## Build 15 verification

The menu bar item now uses AppKit. Only opening the panel creates the SwiftUI hosting controller. Closing the panel releases the controller while retaining the session and the current Details selection. The popover edge and transition follow AppKit defaults.

On the same Apple Silicon Mac, a paired test ran build 14, the lazy-loading prototype twice, then build 14 again. Each run used a disposable preferences domain, a disabled proxy, five seconds of warm-up and seven seconds of sampling before any panel interaction.

| Median in each short run | Build 14 | Lazy-loading prototype |
| --- | --- | --- |
| Physical footprint | 16.5 and 16.7 MiB | 12.8 and 12.8 MiB |
| RSS | 80.6 and 80.7 MiB | 68.0 and 67.9 MiB |

The average of the paired medians fell by about 23% for physical footprint and 16% for RSS. Shared pages and system memory pressure affect RSS. The 60 MB RSS target remains open. A separate 60-second idle sample of the first build 15 candidate measured 12.9 MiB physical footprint, 64.5 MiB RSS and 0.010% of one core with the proxy disabled.

The desktop test exercised 20 open and close cycles. The compact panel measured 324 × 215 points and expanded to 324 × 446. The test checked each controller through a weak reference after dismissal. The SwiftUI framework may keep shared caches after the controller is released.

Both profiles reached API 200 and Gateway 101. The live simulated wake check preserved the original engine. A normal Discord launch produced one managed relaunch and nine connections through the local listener. The tester confirmed channel access and voice on build 15. Voice still uses a separate UDP path. With Discord connected, sequential 15-second samples showed 14.5 MiB median physical footprint for Kıyı and 2.6 MiB for the engine. The engine PID remained stable.

### Additional optional tests

Run from the repository root in a local graphical session. Use a visible menu bar and allow the automated clicks to finish. The test creates its own menu item with no proxy, login registration or Discord relay. The traffic test uses an isolated listener on port 18753 and checks 16 KiB payloads in both directions over SOCKS5 and HTTP CONNECT.

```bash
set -o pipefail
out=$(mktemp -d)
./Tools/test-menu.sh
swiftc Sources/Engine.swift Tests/main.swift -o "$out/args"
"$out/args" | python3 Tests/check.py Kiyi.app/Contents/MacOS/ciadpi --measure-load
```

| Local engine, 15 s per profile | Verified traffic | CPU, one core | Median physical footprint |
| --- | --- | --- | --- |
| Light | 73.9 MiB | 1.001% | 1.2 MiB |
| Power | 72.9 MiB | 1.068% | 1.2 MiB |

These samples exercise paced local transfers. They do not measure internet throughput, voice quality or battery use.

## Remaining verification

- Check an existing session before and after physical sleep, wake and a Wi-Fi to Ethernet transition.
- Run on Intel hardware. Both executables cross-compiled for x86_64 targeting macOS 14.
- Measure long-term load, battery use and RSS across more devices. Track engine endurance separately from the menu app.
