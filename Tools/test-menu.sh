#!/bin/bash
# Run in a logged-in desktop session with visible menu bar space.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
out="$tmp/KiyiMenuTest.app"
mkdir -p "$out/Contents/MacOS"
ditto Resources "$out/Contents/Resources"
cp Info.plist "$out/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string local.kiyi.tests.menu "$out/Contents/Info.plist"
plutil -replace CFBundleExecutable -string KiyiMenuTest "$out/Contents/Info.plist"
swiftc -D MENU_GEOMETRY_TEST -module-cache-path "$tmp/modules" \
    Sources/{Engine,Diagnostics,Alerts,Session,Startup,Routing,DiscordRelay,Connectivity,Wave,Panel,Settings,StatusMenu}.swift \
    Tests/Menu.swift -o "$out/Contents/MacOS/KiyiMenuTest"
codesign -fs - "$out"
for dir in Resources/*.lproj; do
    language=$(basename "$dir" .lproj)
    echo "Testing $language"
    KIYI_TEST_LANGUAGE="$language" "$out/Contents/MacOS/KiyiMenuTest" -AppleLanguages "($language)"
done
