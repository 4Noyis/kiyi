<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/kiyi-dark.svg">
    <img src="docs/images/kiyi-light.svg" width="100%" alt="Kıyı — Open Discord as usual. A Mac menu bar demo with Auto selected and the local proxy on.">
  </picture>
</p>

<p align="center">
  <strong>macOS 14+</strong> &nbsp; · &nbsp; Apple silicon &nbsp; · &nbsp; SwiftUI &amp; AppKit &nbsp; · &nbsp; <a href="LICENSE">MIT</a>
</p>
<p align="center">
  <a href="https://kiyi.dev/">Website</a> &nbsp; · &nbsp;
  <a href="docs/install.md">Install</a> &nbsp; · &nbsp;
  <a href="#first-connection">Quick start</a> &nbsp; · &nbsp;
  <a href="#profiles">Profiles</a> &nbsp; · &nbsp;
  <a href="PRIVACY.md">Privacy</a> &nbsp; · &nbsp;
  <a href="#build-from-source">Build</a> &nbsp; · &nbsp;
  <a href="https://kiyi.dev/docs">Docs</a>
</p>

# Kıyı

Open Discord from the Dock. Kıyı runs a local [ByeDPI](https://github.com/hufrea/byedpi) proxy from the macOS menu bar and applies it to a new Discord session. Your system proxy and DNS settings stay unchanged.

For a branch that has not shipped yet, use the [latest published release](https://github.com/4Noyis/kiyi/releases/latest).

**[Download for Mac](https://github.com/4Noyis/kiyi/releases/download/v1.8.0/Kiyi-1.8.0-arm64.zip)** · Kıyı 1.8.0 (build 28) · Apple silicon · macOS 14 or later

Open the ZIP in Finder and drag **Kiyi.app** to Applications. The app is signed with Developer ID and notarized by Apple. [Release notes](docs/releases/1.8.0.md) · [Installation and optional checksum](docs/install.md)

### Install with Homebrew

With Homebrew 7, add the tap, [review the cask](https://github.com/4Noyis/homebrew-tap/blob/main/Casks/kiyi.rb), then grant trust to that cask and install it.

```sh
brew tap 4noyis/tap
brew trust --cask 4noyis/tap/kiyi
brew install --cask 4noyis/tap/kiyi
```

Already using the ZIP? Keep your existing copy and use the built-in updater. [Homebrew updates and removal](docs/homebrew.md)

## First connection

1. Make sure the official stable Discord app is installed at `/Applications/Discord.app`.
2. Finish your call and quit Discord with **⌘Q**. Open **Kiyi.app** and click the wave in the menu bar.
3. Wait for **Proxy on**. With **Connect on launch** off, click **Start** first.
4. Open Discord from the Dock, Finder or Spotlight. A brief exit and relaunch is expected. Kıyı requests a graceful quit once so it can pass the proxy settings to the new process.

An already open Discord session is left alone. The first process can connect directly before the handoff. To return to a direct connection, quit Discord, click **Stop** in Kıyı and reopen Discord.

## What goes through Kıyı?

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/network-dark.svg">
  <img src="docs/images/network-light.svg" width="100%" alt="Discord app to local ByeDPI proxy managed by Kıyı to Discord servers. Voice goes directly to Discord over UDP.">
</picture>

Discord components that honor the proxy settings use the local route. Voice uses direct UDP, so channels can load even if a call fails. Other apps keep their own network settings. Your public IP stays the same.

The [interactive demo](https://kiyi.dev/#demo) simulates the menu bar locally, including profile selection and sample checks. It never launches Discord or changes your connection.

## macOS controls

Hover over the wave for the current status. The dim wave means off. An exclamation mark means a problem. The gear opens **General**, **Notifications** and **Getting Started**. Persistent problem alerts are opt-in.

| While the panel is open | Shortcut |
| --- | --- |
| Show or hide Details | <kbd>⌘D</kbd> |
| Retest | <kbd>⌘R</kbd> |
| Open Settings | <kbd>⌘,</kbd> |
| Close the panel | <kbd>Esc</kbd> |

Start, stop and check the proxy from the Shortcuts app. See [macOS controls and Shortcuts](docs/macos.md).

## Languages

Kıyı follows your macOS language preferences. The interface, notifications, accessibility labels and Shortcuts phrases are available in English, Turkish, Russian, German, French, Spanish, European Portuguese and Simplified Chinese. English is the fallback when no preferred language matches.

See [translation guidelines](docs/localization.md) and the [compatibility matrix](docs/field-testing.md).

## Profiles

Select a profile while the proxy is stopped. The names are the same in every language.

| Profile | Behavior |
| --- | --- |
| **Auto** | Tries the last successful profile, initially Light. If a startup check fails, it tries the other profile once. |
| **Light** | Splits TCP data and TLS records. |
| **Power** | Also changes segment order and HTTP header formatting. This is the former Türkiye preset. |

Manual profiles stay selected until you switch them. Profiles do not change your country or public IP. Results vary by network.

## Connection recovery

While the proxy is on, Kıyı repeats the public checks after wake or a network change. It keeps the current engine and profile when rechecking an established connection. Failed probes get up to two retries. If a previously working engine exits, Kıyı can restart it up to three times in a minute. **Stop** cancels pending recovery. See [timing, tests and limitations](docs/recovery.md).

## Read the status

Open **Details** for the active profile, local endpoint and checks. When a check fails, one explanation and a suggested next step appear in Details. **Retest** repeats the checks without restarting the proxy and adds a direct HTTPS request to Apple and two system DNS lookups. [Read how diagnostics work](docs/diagnostics.md). During a Discord restart, repeated requests wait and run once after the restart.

| Check | Expected result | What it confirms |
| --- | --- | --- |
| API | HTTP 200 | The public Gateway discovery endpoint responded. |
| Gateway | HTTP 101 | The server accepted a WebSocket upgrade. |

Times are measured to the first response byte. **Proxy on** does not confirm a signed-in Discord session, a successful client update or a voice connection. Discord voice uses a separate UDP path. Some components may ignore the proxy. See [troubleshooting and removal](docs/install.md) and [privacy and network scope](PRIVACY.md).

## Build from source

Use full Xcode 26 or later with the macOS 26 SDK or newer, the App Intents metadata processor and Python 3. In a clean checkout, run the following commands.

```sh
./factory.sh
open Kiyi.app
```

The menu bar item uses AppKit. Kıyı loads the SwiftUI panel on demand and releases its view controller when it closes. The session continues independently.

The default build uses the vendored engine. Tests include local proxy connections on port 18748. Native Liquid Glass controls are used on macOS 26 and newer, with standard controls on earlier systems.

## Project resources

- [Menu bar controls](docs/macos.md) · [Build 16 diagnostics](docs/diagnostics.md) · [Recovery and memory tests](docs/recovery.md) · [RC2 baseline and endurance testing](docs/rc2.md)
- [Contributing and testing](CONTRIBUTING.md) · [Security reports](SECURITY.md) · [Privacy](PRIVACY.md)
- [Release notes](docs/releases/1.8.0.md) · [Distribution checklist](docs/distribution.md) · [Signed updates](docs/updates.md)
- [MIT license](LICENSE) · [Third-party notices and credits](docs/third-party.md)

Kıyı is an independent project. Discord is distributed separately.
