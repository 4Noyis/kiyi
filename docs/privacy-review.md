# Internal privacy review for the 1.9 preview

We compared the [1.8.0 privacy notice](../PRIVACY.md) with the app source for [preview build 29](../Info.plist). This internal review found no app code that uploads diagnostic results, analytics or crash reports. It covers source inspection only. Independent review, live traffic capture, installed binary verification and third-party retention practices remain outside its scope.

## What leaves the Mac

- **Proxy startup and recovery.** [Session](../Sources/Session.swift) runs [Discord checks](../Sources/Engine.swift) through the local proxy, even with Discord closed. Auto fallback and recovery can repeat them. Discord can see the source IP and timing. The probes supply no account token and discard response bodies.
- **Manual Retest.** The [button](../Sources/Panel.swift) and [panel shortcut](../Sources/StatusMenu.swift) request [supplementary checks](../Sources/Diagnostics.swift). These can send a direct HTTPS HEAD request to Apple and query the system resolver for two Discord names. Ordinary connections can also trigger DNS resolution through [ByeDPI](../Vendor/byedpi/proxy.c).
- **Discord launch.** The [relay](../Sources/DiscordRelay.swift) filters launch events and checks the process and app signature before requesting a restart. The [launcher](../Sources/Routing.swift) passes proxy arguments and environment settings to the replacement app. The initial process can connect directly. The probes cannot establish how a particular voice call was routed.
- **Updates.** The preview marker prevents [Sparkle startup](../Sources/Updater.swift). A signed release with automatic checks enabled can contact GitHub independently of the proxy session. Stopping the proxy does not disable updates.

## Local exposure and retention

- The listener binds to loopback. Other local processes can use it without signing in. Stop it after use on a shared Mac. The engine receives the app process environment. Avoid launching Kıyı from a shell containing unrelated secrets.
- The session discards the engine's output and probe errors. Current checks retain status, timing and coarse outcomes in memory. Resolver output passes through a pipe for parsing. Stop clears results and releases [path observation](../Sources/Connectivity.swift). macOS, Discord and update components can keep their own records.
- App preferences cover the selected and last successful profiles, [automatic connection](../Sources/Startup.swift) and [notification opt-in](../Sources/Alerts.swift). macOS manages login items and notification history. The local warning uses generic text. [Shortcuts](../Sources/Intents.swift) returns a phase label that workflows can share.
- [Voluntary feedback](field-testing.md#first-run-feedback) can expose information publicly through GitHub. Use fictional examples and omit logs, identifiers and screenshots. Report security concerns [privately](../SECURITY.md).

## Repeat the review

When diagnostics or update settings change, compare the request triggers, child process arguments, output handling and preference writes with the notice. [Diagnostic fixtures](../Tests/DiagnosticTests.swift) cover output parsing. [Recovery fixtures](../Tests/Recovery.swift) exercise manual triggering and cancellation. Neither measures traffic on a real network.
