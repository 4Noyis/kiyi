#!/bin/bash
set -euo pipefail
dest=${1:?Supply a temporary directory}
archive="$dest/Sparkle.tar.xz"
mkdir -p "$dest/sparkle"
if [[ -n "${KIYI_SPARKLE_ARCHIVE:-}" ]]; then
    cp "$KIYI_SPARKLE_ARCHIVE" "$archive"
else
    curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --retry 2 --max-time 120 --output "$archive" \
        https://github.com/sparkle-project/Sparkle/releases/download/2.11.1/Sparkle-2.11.1.tar.xz
fi
(cd "$dest" && echo 'd1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98  Sparkle.tar.xz' | shasum -a 256 -c -)
tar -xJf "$archive" -C "$dest/sparkle"
codesign --verify --strict --deep "$dest/sparkle/Sparkle.framework"
