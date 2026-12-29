#!/bin/bash
# Build only. No installed apps, network connections or alternate OS required.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CLANG_MODULE_CACHE_PATH="$tmp/modules"
minimum=$(plutil -extract LSMinimumSystemVersion raw -o - Info.plist)
if [[ "$minimum" != 14.0 ]]; then
    echo "Review the macOS test matrix before changing the minimum ($minimum)." >&2
    exit 1
fi

for arch in arm64 x86_64; do
    for version in "$minimum" 15.0 26.0; do
        target="$arch-apple-macosx$version"
        swiftc -typecheck -target "$target" Sources/*.swift
        echo "Type check passed for $target"
    done
    target="$arch-apple-macosx$minimum"
    out="$tmp/$arch"
    Tools/build-engine.sh "$out" "$target"
    swiftc -module-name Kiyi -target "$target" -Osize -whole-module-optimization Sources/*.swift -o "$out/Kiyi"
    for name in Kiyi ciadpi; do
        binary="$out/$name"
        actual=$(xcrun lipo -archs "$binary")
        minos=$(xcrun vtool -show-build "$binary" | awk '$1 == "minos" {print $2}')
        if [[ "$actual" != "$arch" || "$minos" != "$minimum" ]]; then
            echo "$name: expected $target, found $actual with minimum macOS $minos" >&2
            exit 1
        fi
        echo "$name linked for $arch with minimum macOS $minos"
    done
done
