# Third-party notices

Kıyı is distributed under the [MIT license](../LICENSE). The license applies to the project's own code. Upstream components retain their own notices.

| Component | Source and role | Notice |
| --- | --- | --- |
| ByeDPI | [hufrea/byedpi at 306b65d](https://github.com/hufrea/byedpi/tree/306b65d4acb3d9b1bb253974867287fb677b13be), vendored source for the bundled `ciadpi` engine | [MIT, hufrea, 2024](../Vendor/byedpi/LICENSE) |
| kavl | [kavl.h](../Vendor/byedpi/kavl.h), included through ByeDPI's [mpool.h](../Vendor/byedpi/mpool.h) | MIT, Attractive Chaos, 2018. The notice is at the top of the header. |
| Sparkle | [Sparkle 2.11.1](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.1), optional update framework for production builds | The upstream license file includes the framework's MIT notice and additional component notices. Preserve the entire file. |

The ByeDPI snapshot normalizes whitespace on a blank line in `proxy.c`. Kıyı builds the engine from source. The default preview package excludes Sparkle.

## Bundle checklist

Keep the following files in `Kiyi.app/Contents/Resources` when redistributing a build.

- `Kiyi-LICENSE` for Kıyı.
- `LICENSE` for ByeDPI.
- `kavl-LICENSE` for the kavl header.
- `Sparkle-LICENSE` for builds that include Sparkle.

Keep original notices in source archives. When changing the vendored revision, compare upstream files, review license headers and embedded dependencies, document local changes, and check the final bundle again.

## Project references

[GoodbyeDPI-Turkey's macOS scripts](https://github.com/cagritaskn/GoodbyeDPI-Turkey/blob/master/macos/scripts/_lib.sh) informed the profile options. The reference project uses the [Apache License 2.0](https://github.com/cagritaskn/GoodbyeDPI-Turkey/blob/master/LICENSE). Kıyı does not bundle those scripts or the Windows GoodbyeDPI and WinDivert binaries. Discord is an independently distributed third-party app.
