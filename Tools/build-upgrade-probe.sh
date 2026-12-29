#!/bin/bash
# Prepare a separate, team-signed controller on the trusted signing Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
source_app=${1:?Path to the verified build 24 Kiyi.app}
: "${KIYI_DEVELOPER_ID:?Set the Developer ID Application identity}"
codesign --verify --strict --deep "$source_app"
xcrun stapler validate "$source_app"
[[ $(plutil -extract CFBundleVersion raw -o - "$source_app/Contents/Info.plist") == 24 ]] || exit 1
[[ $(plutil -extract CFBundleIdentifier raw -o - "$source_app/Contents/Info.plist") == local.kiyi.desktop ]] || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CLANG_MODULE_CACHE_PATH="$tmp/modules"
app="$tmp/Probe.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS"
ditto "$source_app/Contents/Frameworks" "$contents/Frameworks"
python3 - "$contents/Info.plist" <<'PY'
import plistlib, sys
info = dict(CFBundleName="Kiyi Upgrade Probe", CFBundleVersion="1", CFBundleShortVersionString="1.0",
            CFBundleExecutable="Probe", CFBundlePackageType="APPL", LSUIElement=True,
            CFBundleIdentifier="local.kiyi.signedprobe", TestURL="http://127.0.0.1:39071/",
            NSAppTransportSecurity={"NSAllowsLocalNetworking": True})
with open(sys.argv[1], "wb") as file:
    plistlib.dump(info, file)
PY
swiftc -target arm64-apple-macosx14.0 -D SIGNED_UPGRADE -F "$contents/Frameworks" \
    -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' \
    Sources/Updater.swift Tests/UpgradeHost.swift Tests/SignedUpgrade.swift -o "$contents/MacOS/Probe"
codesign --options runtime --timestamp --sign "$KIYI_DEVELOPER_ID" "$app"
codesign --verify --deep --strict "$app"
mkdir -p dist
[[ ! -e dist/Probe.zip ]] || exit 1
ditto -ck --keepParent "$app" dist/Probe.zip
shasum -a 256 dist/Probe.zip
