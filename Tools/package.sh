#!/bin/bash
# Sign a tested copy of Kiyi.app. Keep the development bundle intact.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${KIYI_DEVELOPER_ID:?Set the full Developer ID Application certificate name}"
: "${KIYI_NOTARY_PROFILE:?Set a notarytool keychain profile}"
: "${KIYI_UPDATE_PUBLIC_KEY:?Set the Sparkle public key}"
[[ "$KIYI_DEVELOPER_ID" == "Developer ID Application: "* ]] || {
    echo "A Developer ID Application signing identity is required." >&2
    exit 1
}

plist=Kiyi.app/Contents/Info.plist
version=$(python3 Tools/update_policy.py package "$plist")
for binary in Kiyi ciadpi; do
    lipo "Kiyi.app/Contents/MacOS/$binary" -verify_arch arm64
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/Kiyi.app"
ditto Kiyi.app "$app"
framework="$app/Contents/Frameworks/Sparkle.framework"
helpers="$framework/Versions/B"
[[ -d "$helpers" ]] || exit 1
sign() {
    codesign --force --timestamp --options runtime --sign "$KIYI_DEVELOPER_ID" "$@"
}

# Sign from the inside out. Downloader requires Sparkle's sandbox entitlements.
sign "$helpers/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$helpers/XPCServices/Downloader.xpc"
sign "$helpers/Autoupdate"
sign "$helpers/Updater.app"
sign "$framework"
sign "$app/Contents/MacOS/ciadpi"
sign "$app"
codesign --verify --strict --deep "$app"

ditto -c -k --keepParent "$app" "$tmp/submission.zip"
notary=(--keychain-profile "$KIYI_NOTARY_PROFILE")
if [[ -n "${KIYI_SIGNING_KEYCHAIN:-}" ]]; then
    notary+=(--keychain "$KIYI_SIGNING_KEYCHAIN")
fi
xcrun notarytool submit "$tmp/submission.zip" "${notary[@]}" \
    --wait --timeout 30m --output-format json > "$tmp/response.json"
cat "$tmp/response.json"
[[ "$(plutil -extract status raw -o - "$tmp/response.json")" == Accepted ]] || exit 1
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"

archive="Kiyi-$version-arm64.zip"
ditto -c -k --keepParent "$app" "$tmp/$archive"
ditto -x -k "$tmp/$archive" "$tmp/verified"
codesign --verify --strict --deep "$tmp/verified/Kiyi.app"
xcrun stapler validate "$tmp/verified/Kiyi.app"
mkdir -p dist
mv "$tmp/$archive" dist/
(cd dist && shasum -a 256 "$archive" > "$archive.sha256" && shasum -a 256 -c "$archive.sha256")
