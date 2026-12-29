#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d "$PWD/.kiyi-build.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
MACOSX_DEPLOYMENT_TARGET=$(plutil -extract LSMinimumSystemVersion raw -o - Info.plist)
export MACOSX_DEPLOYMENT_TARGET
export CLANG_MODULE_CACHE_PATH="$tmp/modules"
Tools/build-engine.sh "$tmp/byedpi"
app="$tmp/Kiyi.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp LICENSE "$app/Resources/Kiyi-LICENSE"
awk '{print} /^\*/ {exit}' Vendor/byedpi/kavl.h > "$app/Resources/kavl-LICENSE"
grep -q 'Attractive Chaos' "$app/Resources/kavl-LICENSE"
cp Vendor/byedpi/LICENSE "$app/Resources/"
cp "$tmp/byedpi/ciadpi" "$app/MacOS/"
swiftc Sources/Engine.swift Tests/main.swift -o "$tmp/tests"
"$tmp/tests" | python3 Tests/check.py "$app/MacOS/ciadpi"
swiftc Sources/{Engine,Diagnostics,Alerts,Session,Startup,Routing,DiscordRelay,Connectivity,Intents}.swift Tests/{Lifecycle,Recovery,DiagnosticTests,AlertsTests}.swift -o "$tmp/lifecycle"
"$tmp/lifecycle"
# The panel interaction test runs only on a desktop with a visible menu bar.
swiftc -D MENU_GEOMETRY_TEST -typecheck Sources/{Engine,Diagnostics,Alerts,Session,Startup,Routing,DiscordRelay,Connectivity,Wave,Panel,Settings,StatusMenu}.swift Tests/Menu.swift
cp Info.plist "$app/"
Tools/update-build.sh "$app" "$tmp"
mkdir "$tmp/Kiyi.iconset"
swiftc Sources/Wave.swift Tools/Icon.swift -o "$tmp/icon"
"$tmp/icon" "$tmp/Kiyi.iconset"
iconutil -c icns "$tmp/Kiyi.iconset" -o "$app/Resources/Kiyi.icns"
plutil -lint Info.plist Resources/*.lproj/*.strings
cp -R Resources/*.lproj "$app/Resources/"
# Use an isolated main bundle to exercise macOS language selection without launching Kıyı.
probe="$tmp/LanguageTest.app/Contents"
mkdir -p "$probe/MacOS"
cp "$app/Info.plist" "$probe/"
plutil -replace CFBundleIdentifier -string local.kiyi.tests.languages "$probe/Info.plist"
plutil -replace CFBundleExecutable -string LanguageTest "$probe/Info.plist"
ditto "$app/Resources" "$probe/Resources"
swiftc -parse-as-library Tests/Resources.swift -o "$probe/MacOS/LanguageTest"
"$probe/MacOS/LanguageTest"
for pair in en-US:en tr-TR:tr de-AT:de fr-CA:fr es-MX:es pt-PT:pt-PT pt-BR:pt-PT ru-RU:ru zh-CN:zh-Hans it-IT:en it-IT,fr-CA:fr; do
    KIYI_TEST_LANGUAGE="${pair##*:}" "$probe/MacOS/LanguageTest" -AppleLanguages "(${pair%:*})"
done
for binary in Kiyi ciadpi; do
    actual=$(xcrun vtool -show-build "$app/MacOS/$binary" | awk '$1 == "minos" {print $2}')
    test "$actual" = "$MACOSX_DEPLOYMENT_TARGET" || exit 1
done
codesign -fs - "$app/MacOS/ciadpi"
codesign -fs - "$tmp/Kiyi.app"
codesign --verify --deep --strict "$tmp/Kiyi.app"

# Replace only a prior Kiyi build, after verifying the entire new bundle.
if [[ -e Kiyi.app || -L Kiyi.app ]]; then
    test ! -L Kiyi.app
    test "$(plutil -extract CFBundleIdentifier raw -o - Kiyi.app/Contents/Info.plist)" = local.kiyi.desktop
    mv Kiyi.app "$tmp/previous.app"
fi
if ! mv "$tmp/Kiyi.app" Kiyi.app; then
    if [[ -d "$tmp/previous.app" ]]; then mv "$tmp/previous.app" Kiyi.app; fi
    exit 1
fi
