# Install, troubleshoot and remove Kıyı

## Before installing

- Kıyı 1.7.0 (build 26) targets Apple Silicon and macOS 14 or later. Check **About This Mac** for the chip and OS version.
- Use the official stable Discord desktop client in `/Applications/Discord.app`. The launcher checks its bundle identity and Developer ID signature. Other clients, including PTB and Canary, are outside this launch flow.
- Kıyı starts its local proxy by default. Starting it contacts Discord for [public connectivity checks](../PRIVACY.md) even when the client is closed.

## Download and install

For [Homebrew installation and updates](homebrew.md), use the project tap. For a manual installation, follow the ZIP steps below.

1. [Download Kıyı 1.7.0 (build 26) for Mac](https://github.com/4Noyis/kiyi/releases/download/v1.7.0/Kiyi-1.7.0-arm64.zip). The ZIP contains a Developer ID signed app with a stapled Apple notarization ticket.
2. Finish any call and quit Discord with **⌘Q**. If replacing Kıyı, disable **Open at login** in the old copy, stop the proxy and quit it.
3. Double-click the ZIP in Finder if your browser has not already expanded it. Drag **Kiyi.app** to Applications. Keep one copy.
4. Open **Kiyi.app** from Applications. If macOS blocks the app, keep security checks enabled and [report the problem](../SECURITY.md).
5. Click the menu bar wave. Wait for **Proxy on**, then open Discord normally. Kıyı can briefly restart the new Discord process once.

<details>
<summary>Optional · Verify the ZIP before opening it</summary>

In the folder containing the original ZIP, run `shasum -a 256 Kiyi-1.7.0-arm64.zip`. The SHA-256 for build 26 is `6a832a26c7a135b90e6d35f28f2fb8ea79e19c1b10a4ee76ef3c86f0aa1eb432`. If it differs, stop and discard the file.

</details>

## Startup settings

Open the gear in the panel and choose **General**. **Connect on launch** starts the proxy when Kıyı opens. It defaults to on and respects your saved choice. **Open at login** starts Kıyı when you sign in to macOS. It defaults to off. macOS can ask you to approve the login item in System Settings. Install the app in its final location first.

## Start Discord from Terminal (optional)

For an explicit launch when both applications are closed, use the command below. It asks Kıyı to start the proxy and open Discord after both startup checks pass.

```sh
open /Applications/Kiyi.app --args --desktop
```

## Menu and notifications

Open the wave and click the gear or press **⌘,**. **Getting Started** opens only when selected. Under **Notifications**, the persistent problem alert is off by default. Enabling it requests macOS permission. If access was denied, allow Kıyı under System Settings → Notifications, then enable it again in Kıyı. See [macOS controls](macos.md) for details.

## Troubleshooting

Open **Details** to see the latest problem and one suggestion. **Retest** also contacts Apple directly over HTTPS and uses system DNS for two Discord names. For details, see [diagnostics](diagnostics.md).

| Symptom | What to check |
| --- | --- |
| No Dock icon for Kıyı | Look for the wave in the macOS menu bar. |
| Proxy unavailable | Check for a second copy. To identify a port conflict, run `lsof -nP -iTCP:18743 -sTCP:LISTEN` locally. Do not post the output. |
| Check failed | Check that the Mac is online. Allow the two automatic retries or open **Details** and use **Retest**. If it still fails, quit Discord, stop the proxy, choose the other manual profile and start again. |
| Discord stays on the startup screen | Confirm the client location and version. Quit Discord with **⌘Q**, wait for **Proxy on** and reopen it. After three managed restarts in 20 seconds, wait 20 seconds before trying again. |
| Text works but voice fails | The Gateway check does not exercise the voice UDP path. Report the two results separately. |

When reporting a problem, follow the [reporting guidelines](../CONTRIBUTING.md). Keep raw logs and account data off the issue tracker.

## Return to a direct connection or uninstall

1. Quit Discord. In Kıyı, open **Settings → General** and turn off **Open at login** if enabled.
2. Click **Stop**, then **Quit**. Reopen Discord normally for a direct connection.
3. To uninstall a ZIP installation, move **Kiyi.app** to the Trash. For Homebrew, run `brew uninstall --cask 4noyis/tap/kiyi`. If a login entry remains, remove Kıyı from Login Items in System Settings.
4. Removing the app can leave its preferences behind. To erase only the Kıyı preference domain, quit every copy first and run `defaults delete local.kiyi.desktop`. This resets preferences for all builds using that identifier.

Earlier previews could create a separate browser profile at `~/Library/Application Support/Kiyi/Chrome`. This version does not use or delete it. Review any saved browser data before deciding whether to remove that folder. Kıyı does not change system DNS or proxy settings. No network reset is needed to uninstall it.
