# Privacy and network scope

This describes Kıyı 1.8.0 (build 28) for macOS. Kıyı runs on the Mac and has no project-operated account service, analytics SDK or crash uploader.

## What happens on connection

- **Local listener.** ByeDPI accepts SOCKS5 and HTTP CONNECT requests at `127.0.0.1:18743`. Other processes on the same Mac can reach this listener. It is not restricted to the Discord process. Stop the proxy when you finish, especially on a shared computer.
- **Public checks.** On startup, manual retest and automatic recovery, Kıyı requests `https://discord.com/api/v10/gateway` and attempts a WebSocket upgrade at `gateway.discord.gg`. Auto can repeat the checks with another profile. These requests use no Discord account token. Discord and its infrastructure receive connection metadata, including the public IP and request time.
- **Manual Retest only.** When you select Retest or press ⌘R in the panel with an active proxy and a network path, Kıyı also makes one direct HTTPS HEAD request to `https://www.apple.com/` and asks the macOS resolver about `discord.com` and `gateway.discord.gg`. The Apple check bypasses the local proxy and does not follow redirects. Apple can see the source IP and request metadata. The system resolver can use cached information or contact its configured DNS services. Automatic checks do not run these three extra checks.
- **Connection recovery.** While the proxy is active, Kıyı observes macOS sleep, wake and network path notifications. It compares paths in memory and does not log network identifiers. Wake, path changes and engine restarts can trigger the same public checks even with Discord closed. Failed checks can trigger two more attempts. Stop cancels scheduled checks and removes observers. See [recovery details](docs/recovery.md).
- **App launches.** While active, Kıyı receives macOS app launch notifications and filters for Discord. It uses process identifiers and launch timing to avoid restarting existing sessions or starting a loop. This does not require reading Discord messages or credentials.
- **Traffic.** The proxy processes connection data locally. Kıyı does not install a root certificate or decrypt Discord TLS content. The initial Discord process and components that ignore proxy settings can connect directly. Voice uses a separate UDP path. Kıyı does not hide your IP or provide a VPN. Network operators and DNS resolvers may observe destinations.

## macOS integration

- Panel shortcuts are scoped to the open panel. Kıyı does not install a global keyboard listener. Shortcuts actions use the same session as the panel and return its current status text. A workflow you build can use that text.
- Connection notifications are opt-in. Only enabling the switch requests permission. The local notification contains a generic connection warning and directs you to Details. It contains no usernames, server names, IP addresses, network names or diagnostic results. macOS controls delivery, visibility and Notification Center history.

## What stays on your Mac

Kıyı saves the chosen profile, last successful profile, automatic connection preference and notification opt-in in macOS preferences. macOS manages the optional login item. Current check results and timing appear in the panel. Kıyı retains only current results in memory. The next test, Stop or a network transition clears the supplementary results. Kıyı keeps no error history, saves no DNS answers and sends no diagnostic reports. The operating system and Discord can keep their own diagnostics, caches and logs.

The signed download includes Sparkle. If you enable automatic checks, Sparkle can contact GitHub for the signed update feed and release downloads. Downloading the ZIP from the website also connects your browser to GitHub. A default source build omits Sparkle. See [signed updates](docs/updates.md). Third-party services apply their own policies.

[Stop Kıyı or remove its settings](docs/install.md) at any time. If you report a bug, share only the minimum [sanitized information](CONTRIBUTING.md). Avoid including raw logs, screenshots of conversations, identifiers, credentials or network traces.
