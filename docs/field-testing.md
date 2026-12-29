# International compatibility checks

## 1.6 preview (build 26)

Run `./Tools/test-compatibility.sh` from the repository root with Xcode 26 or later. It type-checks the offline app for macOS 14, 15 and 26 deployment targets on arm64 and x86_64 using the installed SDK. It links the app and engine at the minimum version and checks each Mach-O architecture and deployment target. No app is launched and no release is produced. Cross-compilation alone cannot establish runtime support or qualify an Intel download.

Keep a separate record for each actual machine and build. Only run the installation checks on an authorized disposable desktop. Never reset another user's preferences or interrupt a call.

| Scenario | Evidence needed to pass |
| --- | --- |
| First open | Extract a signed ZIP downloaded through a browser. Record Gatekeeper behavior, menu access and successful startup. An ad hoc build cannot qualify this check. |
| Login and settings | In a fresh test account, change the profile and startup preferences. Quit and reopen. Verify both settings, then verify login behavior after signing out and back in. Restore the original login setting. |
| Update | Follow the [signed rehearsal](updates.md#developer-id-upgrade-rehearsal). Check the installed build, consent, profile and login settings again with the normal UI. |
| Discord update | After an actual client update, launch normally. Check for repeated restarts, channel access and audio in both directions. Simulated launcher events only exercise the launch rules. |
| Wake and network changes | Follow [field observation](recovery.md#optional-field-observation). Record the physical transition separately, then verify the client and voice. |
| Removal | Follow the [removal guide](install.md). Confirm the listener is gone, no login item starts the app, and a fresh client launch uses the original connection settings. |

## 1.5.4 (build 25)

The private Apple silicon rehearsal passed on a fresh macOS 26 runner. The test extracted the signed ZIP, verified Gatekeeper and launched build 25. It then installed build 24, exercised the Sparkle replacement with a local copy of the signed feed, verified the installed files and launched build 25 again. The saved Light profile survived the update.

The controller handled consent. Proxy startup and automatic update checks were off. This test does not cover the browser quarantine prompt, public hosting, a real user’s consent, login items, Discord voice or physical sleep and network changes.

On one Apple silicon Mac, a normal Discord launch connected to the local proxy after installing build 25. The tester confirmed channel access and two-way voice. Voice travels directly over UDP. This observation does not predict results on another network. A separate copy with a manually applied quarantine flag passed Gatekeeper assessment. The exact first-open prompt was not recorded.

Two additional testers reported that the downloaded ZIP opened and the app started normally on their MacBooks. They reported no problems using it. Their macOS versions, chip models, individual voice tests, sleep and network changes were not recorded.

## Earlier evidence from the build 18 preview

| Environment | Evidence | Still open |
| --- | --- | --- |
| Apple Silicon, macOS 27.2.1 | Local build, 11 language preference lists, 160 panel cycles, 24 settings layouts, engine and lifecycle checks | Other machines and network conditions |
| Apple Silicon, macOS 14 and 15 | Deployment target 14.0 | Physical device checks with standard controls |
| Apple Silicon, macOS 26 | CI target | Desktop interaction and Liquid Glass on hardware |
| Intel | Both executables cross-compiled for x86_64, minimum macOS 14 | Native build and runtime on Intel hardware |

The preview archive contains Apple Silicon executables. Test Intel with a separate build. No country-level availability is established by language tests. All six new translations await independent review by fluent speakers.

## Voluntary checks

Use only an authorized private build. Test where permitted and only when restarting Discord will not interrupt a call. For a language-only review, use the [isolated menu test](localization.md) and skip network checks.

1. Record the build, chip family, macOS major version and interface language. Note the network type only if useful. Leave location blank unless you choose to share a broad region.
2. Follow [first connection](../README.md#first-connection). Check one normal Discord launch and whether the channel list opens. Record the API and Gateway results separately. Manual Retest makes [additional requests](diagnostics.md).
3. If comfortable, test voice with a consenting participant. Record whether sending and receiving audio work. Voice uses direct UDP. A successful proxy check cannot establish voice quality.
4. Optionally repeat after normal sleep and wake or a network change. Record recovery and any unexpected restarts. Stop if the client repeatedly relaunches. Use the [removal guide](install.md) to return to a direct connection.

### Optional local worksheet

Keep the worksheet offline or share only the relevant fields with an authorized reviewer. GitHub associates issues with an account. Do not assume anonymity. Kıyı collects no test history and sends no reports. Omit names, account details, server or channel names, addresses, providers, exact locations, timestamps, raw logs, recordings and screenshots.

```text
Build / chip family / macOS major version
Language / screen / wording or layout issue
Optional broad region / network type
Profile / normal launch / channel list
API / Gateway / voice send / voice receive
Wake / network transition / removal
Expected result / observed result / reproducible steps
```

Use passed, failed or untested for each observation. Maintainers should summarize results by build and platform, distinguish simulations from real devices and avoid putting individual submissions in source control. Review regional advice only after independent observations on multiple networks. Do not infer a tester's country from their language.
