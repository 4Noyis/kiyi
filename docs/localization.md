# Translating Kıyı

macOS selects a localization at launch from the user's preferred languages, including any app-specific preference. When no preferred language matches, the development language is English. Kıyı has no language picker and writes no language preferences.

| Resource | Language | Example preference |
| --- | --- | --- |
| en | English | en-US |
| tr | Turkish | tr-TR |
| ru | Russian | ru-RU |
| de | German | de-AT |
| fr | French | fr-CA |
| es | Spanish | es-MX |
| pt-PT | European Portuguese | pt-PT or pt-BR |
| zh-Hans | Simplified Chinese | zh-CN |

Portuguese uses vocabulary from Portugal. There is no separate Brazilian or Traditional Chinese translation. Language selection has no effect on network behavior or profile choice.

## Review or contribute

1. Work in the authorized repository. Open a small change per language. For a wording correction, include the language, screen, English key, proposed wording and reason. Keep discussion in English and quote the translated text as needed.
2. Compare the two tables under `Resources/<language>.lproj` with `en.lproj`. Keep UTF-8, one entry per line and the exact English keys. Translate values only. Use concise, natural labels. Keep the product names Kıyı and Discord, profile names Auto, Light and Power, technical acronyms, port numbers and keyboard shortcuts intact.
3. Keep exactly one literal `${applicationName}` in every Shortcuts phrase. Use the same wording for actions in the panel, help, accessibility labels and Getting Started. Distinguish a local proxy state from a successful connection to a Discord voice channel.
4. Run `./factory.sh`. It checks key parity, nonempty values, shortcut metadata and language selection in a separate process per preference list. To introduce another language, add its resource directory, the expected language in `Tests/Resources.swift`, a preference case in `factory.sh` and an entry in this table.
5. From a desktop with space on the menu bar, run `./Tools/test-menu.sh`. A temporary app exercises the panel 20 times per language and measures all three settings sections. It uses isolated preferences and starts no proxy. Each process gets its language on the command line.
6. Request review from a fluent speaker. Check the collapsed panel, expanded guidance, settings, high contrast, light and dark appearance, keyboard navigation, VoiceOver and Shortcuts. Record any untested items in the pull request. Use sample data without personal information.

The panel starts at 324 points and can grow to 372. Settings can grow from 460 to 510 points. Width depends on measured text and stays fixed while the panel expands. Explanations can wrap. Keep a translation review open until a speaker has confirmed the wording in context.
