# Menu, accessibility and Shortcuts · 1.8.0, build 28

The menu bar wave is dim when stopped, solid while starting, checking or connected, and marked with an exclamation point on failure. Hover over it for the exact state. The menu button exposes the same localized state to accessibility clients.

## Panel shortcuts

| Keys | Effect |
| --- | --- |
| ⌘D | Expand or collapse Details |
| ⌘R | Run a manual [Retest](diagnostics.md) when the engine is available and idle, even with Details collapsed |
| ⌘, | Open Settings |
| Escape | Close the panel without stopping the engine |
| ⌘W | Close the settings window when it has focus |

A local key monitor belongs to the panel window and is removed on dismissal. Holding a panel shortcut does not repeat its action. VoiceOver key combinations pass through. The menu button exposes whether the panel is expanded. Results combine the endpoint, outcome and timing for VoiceOver. Reduce Motion suppresses the wave and popover animations. Increase Contrast and Reduce Transparency use standard controls in place of glass effects. Liquid Glass requires macOS 26 or later.

## Settings

- **General** contains Open at login and Connect on launch. Previous preferences carry over.
- **Notifications** is off by default. Enabling it requests macOS permission. A failed check must exhaust automatic retries and remain unsuccessful for 15 more seconds. An unavailable network or terminal engine failure also uses the 15-second delay. One alert is sent per incident. Retesting or sleeping pauses pending delivery. A successful check or manual stop clears the incident without sending another alert.
- **Getting Started** explains when to quit Discord, how to start with Auto and what to expect when reopening Discord. It never appears automatically.

## Shortcuts

Look for Kıyı in the Shortcuts action picker. The app includes Start Proxy, Stop Proxy and Get Proxy Status with titles and phrases in [eight languages](localization.md). Start returns the immediate phase, which can still be Starting. Stop interrupts active proxy connections. Status reads the current session without running a diagnostic. If macOS launches a closed copy of Kıyı, its normal Connect on launch preference still applies. Discovery in Shortcuts and Spotlight depends on macOS indexing the app.

## Verification

The factory verifies three App Intents and the packaged shortcut metadata and localization keys. Tests use disposable preferences, an isolated session and a fake notification service. Run the [menu test](recovery.md#additional-optional-tests) in a graphical session to exercise panel dismissal, controls, status images, settings sizing and view release.

Preview build 27 passed 20 open and close cycles per language in all eight languages. The test also checked the menu button’s accessibility values, keyboard handling, view release and panel geometry. VoiceOver speech, Shortcuts discovery and real notification delivery still need manual verification. Do not enable notifications to run the automated suite.

## Follow-up for customizable shortcuts

Keep the existing defaults until a separate settings design is reviewed. Before implementation, cover conflicts with system and VoiceOver commands, keyboard layouts, restoring defaults and migration of saved choices. Keep actions scoped to the open panel without global keyboard monitoring.
