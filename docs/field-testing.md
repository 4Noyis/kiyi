# International compatibility checks

## Proposed 1.9 pilot

The question is whether a new user can install Kıyı and reach Discord channels using only the published instructions. This is a plan for 20–50 volunteers. The [current release](releases/1.8.0.md) provides a baseline. Only count a 1.9 build once it has been approved for testing and identified by build number.

- Start with five volunteers, mostly first-time users. Include upgrades separately. Seek Apple silicon Macs across macOS 14, 15 and newer versions, different interface languages and everyday network types. Use one [installation method](install.md#download-and-install) per Mac. Check which build the ZIP or Homebrew actually installed.
- Use the [voluntary checks](#voluntary-checks) below. Count one first attempt per volunteer per build. A self-service pass means the app opens with normal macOS protections, the proxy starts and the channel list appears without live help or a restart loop. Record recovery after troubleshooting separately.
- Review the first five attempts before expanding toward 20–50. If an installation or launch problem recurs, try to reproduce it on another Mac. For confusing instructions, revise the affected step and try it with a new reader. Pause affected tests for any security concern.
- At the next review, summarize available observations by build and installation method. Separate first installs, upgrades, assisted attempts and untested steps. List missing coverage and unresolved problems. Public issues are self-selected. Downloads and silence cannot establish a success rate.

## 1.8.0 (build 28)

A clean Apple silicon runner on macOS 15.8.3 passed ZIP extraction, Gatekeeper assessment and launch. A [Sparkle rehearsal](updates.md#developer-id-upgrade-rehearsal) upgraded build 26 (1.7.0) to build 28 and preserved Light. A controller handled consent. The runner had no Discord client.

On a physical Mac, Discord opened normally through build 28. The API returned HTTP 200 and the Gateway upgraded with HTTP 101. Two-way voice was confirmed separately on the build 27 preview. The 72-hour loopback test uses a 1.6 preview. These checks do not establish 1.9 behavior.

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

Test only where permitted, with a published release or an approved preview. For a language-only review, use the [isolated menu test](localization.md) and skip network checks.

1. Finish any call and quit stable Discord with **⌘Q**. Follow [first connection](../README.md#first-connection). Look for the menu bar wave and **Proxy on**. Leave Auto selected on a fresh install. On upgrade, check the saved profile.
2. Open Discord from the Dock. One brief relaunch is expected. Check whether channels appear. Stop if Discord repeatedly relaunches. To return to a direct connection, quit Discord, stop Kıyı and reopen Discord.
3. Note the first result before troubleshooting. In **Details**, check API and Gateway separately. Manual [Retest](diagnostics.md) can also contact Apple directly and query system DNS for two Discord names.
4. Optionally check voice with a consenting participant. Record send and receive separately. Voice uses direct UDP. Optionally check again after a natural wake or network change and record recovery separately.

### Optional local worksheet

Kıyı sends no test reports. Keep this worksheet offline. Mark each check passed, failed or untested. If you volunteer observations for review, share only the relevant non-sensitive fields. Keep individual submissions out of source control.

```text
Build / chip family / macOS major version / language
ZIP or Homebrew / first install or upgrade / profile
First open / proxy startup / normal Discord launch / channel list
First step needing help / recovery after troubleshooting
API / Gateway / voice send / voice receive
Wake / network change / removal
```

### First-run feedback

No submission is required. **GitHub issues are public and linked to your account.** Write in English. Omit names, account and server details, addresses, locations, providers, credentials, logs, screenshots, recordings and packet captures.

- [Bug report](https://github.com/4Noyis/kiyi/issues/new?template=bug_report.yml) for a reproducible failure. Include build, macOS version, chip family, profile, installation method, shortest steps and whether Discord was already open. Compare expected and observed startup, text and voice separately. Share only API and Gateway status codes from diagnostics.
- [Feature request](https://github.com/4Noyis/kiyi/issues/new?template=feature_request.yml) for an unclear step. Use a fictional example of where a first-time user got stuck and how they would recognize success.
- [Private security report](../SECURITY.md) for unexpected downloads, unrequested restarts or changes to system network settings. Keep these details out of public issues.
