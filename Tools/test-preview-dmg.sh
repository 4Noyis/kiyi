#!/bin/bash
# Verify that invalid inputs are rejected before any image or signing command.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/Tools" "$tmp/Kiyi.app/Contents" "$tmp/mock"
cp Tools/preview-dmg.sh "$tmp/Tools/"
cp Info.plist "$tmp/"
cd "$tmp"
for name in codesign diskutil hdiutil; do
    printf '#!/bin/bash\necho "$0" > unexpected-call\nexit 1\n' > "mock/$name"
    chmod +x "mock/$name"
done
export PATH="$tmp/mock:$PATH"
reject() {
    if ./Tools/preview-dmg.sh > /dev/null 2>&1 || [[ -e unexpected-call || -d dist ]]; then
        echo "Preview guard failed: $1" >&2
        exit 1
    fi
}
app=Kiyi.app/Contents/Info.plist
plutil -replace CFBundleIdentifier -string local.kiyi.desktop Info.plist
plutil -replace KiyiChannel -string Preview Info.plist
cp Info.plist "$app"
if ./Tools/preview-dmg.sh >/dev/null 2>&1 || ! grep -q '/codesign$' unexpected-call; then
    echo 'Matching preview should reach the mocked signature check.' >&2
    exit 1
fi
rm unexpected-call
for key in CFBundleIdentifier CFBundleVersion CFBundleShortVersionString KiyiChannel LSMinimumSystemVersion; do
    plutil -replace "$key" -string mismatch "$app"
    reject "$key"
    cp Info.plist "$app"
done
plutil -replace KiyiChannel -string Stable Info.plist
cp Info.plist "$app"
reject stable
plutil -remove KiyiChannel Info.plist
cp Info.plist "$app"
reject missing-channel
plutil -insert KiyiChannel -string Preview Info.plist
plutil -remove LSMinimumSystemVersion Info.plist
cp Info.plist "$app"
reject missing-target
echo "OK: preview DMG rejects stale bundles and production builds"
