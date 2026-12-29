#!/bin/bash
# Exercise drag-to-install packaging locally without signing or publishing a release.
set -euo pipefail
cd "$(dirname "$0")/.."

app="$PWD/Kiyi.app"
plist="$app/Contents/Info.plist"
read_key() { plutil -extract "$2" raw -o - "$1"; }
[[ -d "$app" && ! -L "$app" ]] || { echo 'Run ./factory.sh first.' >&2; exit 1; }
[[ "$(read_key Info.plist KiyiChannel)" == Preview ]] || {
    echo 'Only preview builds may enter the local DMG workflow.' >&2
    exit 1
}
[[ "$(read_key Info.plist CFBundleIdentifier)" == local.kiyi.desktop ]] || exit 1
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion KiyiChannel LSMinimumSystemVersion; do
    expected=$(read_key Info.plist "$key") || exit 1
    actual=$(read_key "$plist" "$key") || exit 1
    if [[ -z "$expected" || "$expected" != "$actual" ]]; then
        echo "Stale preview bundle: $key" >&2
        exit 1
    fi
done
version=$(read_key "$plist" CFBundleShortVersionString)
build=$(read_key "$plist" CFBundleVersion)
[[ "$version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ && "$build" =~ ^[0-9]+$ ]] || exit 1
codesign --verify --strict --deep "$app"
for binary in Kiyi ciadpi; do
    lipo "$app/Contents/MacOS/$binary" -verify_arch arm64
done

name="Kiyi-$version-Preview-$build-arm64.dmg"
tmp=$(mktemp -d)
mount="$tmp/volume"
modern=false
if diskutil image create from --help 2>&1 | grep 'volumeName' >/dev/null; then
    modern=true
fi
detach_image() {
    if "$modern"; then
        diskutil eject "$mount"
    else
        hdiutil detach "$mount"
    fi
}
cleanup() {
    if [[ -e "$mount/Kiyi.app" ]] || mount | grep -F " on $mount (" >/dev/null; then
        detach_image || return 1
    fi
    if [[ -d "$mount" ]]; then rmdir "$mount" || return 1; fi
    rm -rf "$tmp"
}
trap cleanup EXIT
mkdir "$tmp/stage" "$mount"
ditto "$app" "$tmp/stage/Kiyi.app"
ln -s /Applications "$tmp/stage/Applications"
image="$tmp/$name"
if "$modern"; then
    diskutil image create from --format UDZO --volumeName 'Kıyı Preview' "$tmp/stage" "$image"
else
    hdiutil create -quiet -format UDZO -volname 'Kıyı Preview' -srcfolder "$tmp/stage" "$image"
fi

hdiutil verify "$image"
if "$modern"; then
    diskutil image attach --readOnly --nobrowse --mountPoint "$mount" "$image"
else
    hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "$image"
fi
[[ "$(readlink "$mount/Applications")" == /Applications ]] || exit 1
codesign --verify --deep --strict "$mount/Kiyi.app"
diff -qr "$app/Contents" "$mount/Kiyi.app/Contents"
detach_image
mkdir -p dist
mv "$image" "dist/$name"
(cd dist && shasum -a 256 "$name" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
