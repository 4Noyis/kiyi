#!/bin/bash
# Prepare a separate, team-signed controller on the trusted signing Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# == 1 || $# == 2 ]] || { echo "Usage: $0 SOURCE_APP [24-25|25-26|26-28]" >&2; exit 1; }
source_app=${1:?Path to the verified source Kiyi.app}
pair=${2-24-25}
: "${KIYI_DEVELOPER_ID:?Set the Developer ID Application identity}"
codesign --verify --strict --deep "$source_app"
xcrun stapler validate "$source_app"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CLANG_MODULE_CACHE_PATH="$tmp/modules"
app="$tmp/Probe.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS"
python3 - "$contents/Info.plist" "$source_app/Contents/Info.plist" "$pair" <<'PY'
import plistlib, runpy, sys
upgrade = runpy.run_path("Tools/test-signed-upgrade.py")
source, _ = upgrade["builds"](sys.argv[3])
with open(sys.argv[2], "rb") as file:
    upgrade["check_release"](plistlib.load(file), source)
info = dict(CFBundleName="Kiyi Upgrade Probe", CFBundleVersion="1", CFBundleShortVersionString="1.0",
            CFBundleExecutable="Probe", CFBundlePackageType="APPL", LSUIElement=True,
            CFBundleIdentifier=upgrade["PROBE_ID"], TestURL=upgrade["SERVER"], TestPair=sys.argv[3],
            NSAppTransportSecurity={"NSAllowsLocalNetworking": True})
with open(sys.argv[1], "wb") as file:
    plistlib.dump(info, file)
PY
ditto "$source_app/Contents/Frameworks" "$contents/Frameworks"
swiftc -target arm64-apple-macosx14.0 -D SIGNED_UPGRADE -F "$contents/Frameworks" \
    -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' \
    Sources/Updater.swift Tests/UpgradeHost.swift Tests/SignedUpgrade.swift -o "$contents/MacOS/Probe"
codesign --options runtime --timestamp --sign "$KIYI_DEVELOPER_ID" "$app"
codesign --verify --deep --strict "$app"
mkdir -p dist
[[ ! -e dist/Probe.zip ]] || exit 1
ditto -ck --keepParent "$app" dist/Probe.zip
shasum -a 256 dist/Probe.zip
