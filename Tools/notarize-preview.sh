#!/bin/bash
# Private, manual preview distribution only. Never publish or enable updates.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
action=${1:-}
case "$action" in
    prepare|submit|finish) ;;
    *) echo 'Usage: Tools/notarize-preview.sh prepare|submit|finish' >&2; exit 2 ;;
esac
read_key() { plutil -extract "$2" raw -o - "$1"; }
fail() { echo "$*" >&2; exit 1; }
[[ "$(read_key Info.plist KiyiChannel)" == Preview ]] || fail 'Expected a private preview.'
[[ "$(read_key Info.plist CFBundleIdentifier)" == local.kiyi.desktop ]] || fail 'Unexpected bundle ID.'
version=$(read_key Info.plist CFBundleShortVersionString)
build=$(read_key Info.plist CFBundleVersion)
[[ "$version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ && "$build" =~ ^[0-9]+$ ]] || fail 'Invalid version.'
base="Kiyi-$version-Preview-$build"
work="$PWD/dist/private-$base"
image="$base-arm64.dmg"
final="$base-notarized-arm64.dmg"
app=Kiyi.app
: "${KIYI_TEAM_ID:?Set the Developer ID team}"
[[ "$KIYI_TEAM_ID" =~ ^[A-Z0-9]{10}$ ]] || fail 'Invalid team ID.'
verify_signature() {
    codesign --verify --deep --strict "$1"
    local info
    info=$(codesign -dvvv "$1" 2>&1)
    grep -Fxq "TeamIdentifier=$KIYI_TEAM_ID" <<< "$info" || fail 'Wrong team.'
    grep -q '^Authority=Developer ID Application:' <<< "$info" || fail 'Wrong certificate type.'
    grep -q '^Timestamp=' <<< "$info" || fail 'Missing secure timestamp.'
}
if [[ "$action" == prepare ]]; then
    [[ -d "$app" && ! -L "$app" && ! -e "$app/Contents/Frameworks" ]] || fail 'Expected a plain preview app.'
    cmp Info.plist "$app/Contents/Info.plist"
    codesign --verify --deep --strict "$app"
    : "${KIYI_SIGNING_ID:?Set the Developer ID Application identity fingerprint}"
    [[ "$KIYI_SIGNING_ID" =~ ^[A-F0-9]{40}$ ]] || fail 'Invalid signing identity.'
    security find-identity -v -p codesigning | awk -v fp="$KIYI_SIGNING_ID" -v team="($KIYI_TEAM_ID)" \
        '$2 == fp && /Developer ID Application:/ && index($0,team) {n++} END {exit n!=1}'
    mkdir -p dist
    mkdir "$work" || fail 'A staging folder already exists. Review it before preparing another image.'
    mkdir "$work/Tools"
    cp Info.plist "$work/"
    cp Tools/preview-dmg.sh "$work/Tools/"
    ditto "$app" "$work/$app"
    cd "$work"
    for item in "$app/Contents/MacOS/ciadpi" "$app"; do
        codesign --force --options runtime --timestamp --sign "$KIYI_SIGNING_ID" "$item"
        verify_signature "$item"
    done
    ./Tools/preview-dmg.sh
    mv "dist/$image" "$image"
    codesign --timestamp --sign "$KIYI_SIGNING_ID" --identifier local.kiyi.desktop.preview.dmg "$image"
    verify_signature "$image"
    hdiutil verify "$image"
    shasum -a 256 "$image" > prepared.sha256
    echo "Prepared $image. No Apple notary submission yet."
    exit 0
fi

: "${KIYI_NOTARY_PROFILE:?Set the notarytool Keychain profile}"
cmp Info.plist "$work/Info.plist"
cd "$work"
[[ "$(shasum -a 256 "$image")" == "$(cat prepared.sha256)" ]] || fail 'Prepared image mismatch.'
verify_signature "$image"
if [[ "$action" == submit ]]; then
    # Even a network failure can follow an accepted upload. Never retry automatically.
    mkdir submission || fail 'Submission already attempted. Check notarytool history.'
    xcrun notarytool submit "$image" --keychain-profile "$KIYI_NOTARY_PROFILE" \
        --no-wait --output-format json > submission/receipt.json
    read_key submission/receipt.json id
    exit 0
fi

id=$(read_key submission/receipt.json id)
xcrun notarytool info "$id" --keychain-profile "$KIYI_NOTARY_PROFILE" --output-format json > submission/status.json
[[ "$(read_key submission/status.json id)" == "$id" ]] || fail 'Unexpected submission ID.'
[[ "$(read_key submission/status.json name)" == "$image" ]] || fail 'Unexpected image name.'
status=$(read_key submission/status.json status)
[[ "$status" == Accepted ]] || fail "Apple status: $status"
xcrun notarytool log "$id" --keychain-profile "$KIYI_NOTARY_PROFILE" > submission/log.json
expected=$(awk '{print $1}' prepared.sha256)
[[ "$(read_key submission/log.json sha256)" == "$expected" ]] || fail 'Apple processed a different file.'
[[ ! -e "../$final" ]] || fail 'The output already exists.'
cp "$image" "$final"
xcrun stapler staple "$final"
xcrun stapler validate "$final"
verify_signature "$final"
hdiutil verify "$final"
spctl --assess --type open --context context:primary-signature --verbose "$final"
mv "$final" ../
cd ..
shasum -a 256 "$final" > "$final.sha256"
shasum -a 256 -c "$final.sha256"
