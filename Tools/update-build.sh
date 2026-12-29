#!/bin/bash
set -euo pipefail
app=${1:?Supply Kiyi.app/Contents}
tmp=${2:?Supply a temporary directory}
plist="$app/Info.plist"
minimum=$(plutil -extract LSMinimumSystemVersion raw -o - "$plist")
arch=$(uname -m)
case "$arch" in
    arm64|x86_64) ;;
    *) echo "Unsupported architecture: $arch" >&2; exit 1 ;;
esac
compile_app() {
    local binary="$app/MacOS/Kiyi" actual
    local target="${arch}-apple-macosx${minimum}"
    echo '["AppIntent","AppShortcutsProvider","AppShortcut","AppEnum","AppEntity","AppIntentsPackage"]' > "$tmp/protocols.json"
    printf '%s\n' "$PWD"/Sources/*.swift > "$tmp/sources"
    printf '%s\n' "$tmp/Kiyi.swiftconstvalues" > "$tmp/values"
    swiftc -module-name Kiyi -Osize -whole-module-optimization -target "$target" \
        -Xfrontend -const-gather-protocols-file -Xfrontend "$tmp/protocols.json" \
        -emit-const-values-path "$tmp/Kiyi.swiftconstvalues" Sources/*.swift "$@" -o "$binary"
    xcrun appintentsmetadataprocessor --output "$app/Resources" \
        --toolchain-dir "$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain" \
        --module-name Kiyi --sdk-root "$(xcrun --sdk macosx --show-sdk-path)" \
        --xcode-version "$(xcodebuild -version | awk '/Build version/ {print $3}')" \
        --platform-family macOS --deployment-target "$minimum" --target-triple "$target" \
        --source-file-list "$tmp/sources" --swift-const-vals-list "$tmp/values" --deployment-aware-processing
    test -s "$app/Resources/Metadata.appintents/extract.actionsdata"
    actual=$(xcrun vtool -show-build "$binary" | awk '$1 == "minos" { print $2 }')
    if [[ "$actual" != "$minimum" ]]; then
        echo "Kiyi deployment target '$actual' differs from LSMinimumSystemVersion '$minimum'." >&2
        exit 1
    fi
}

if [[ -z "${KIYI_UPDATE_PUBLIC_KEY:-}" ]]; then
    if [[ -n "${KIYI_UPDATE_TRACK:-}" ]]; then
        echo "A release track requires a Sparkle public key." >&2
        exit 1
    fi
    if [[ -e "$app/Frameworks/Sparkle.framework" ]]; then
        echo "Use a clean app directory to switch from a release to an offline build." >&2
        exit 1
    fi
    compile_app
    exit 0
fi

python3 Tools/update_policy.py configure "$plist"
Tools/update-dependency.sh "$tmp"
mkdir -p "$app/Frameworks"
ditto "$tmp/sparkle/Sparkle.framework" "$app/Frameworks/Sparkle.framework"
cp "$tmp/sparkle/LICENSE" "$app/Resources/Sparkle-LICENSE"
compile_app -F "$app/Frameworks" -framework Sparkle \
    -Xlinker -rpath -Xlinker '@executable_path/../Frameworks'
