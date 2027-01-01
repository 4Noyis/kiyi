#!/bin/bash
# Build both release tracks in scratch space. Never use a persistent signing key.
set -euo pipefail
set +x
umask 077
cd "$(dirname "$0")/.."
root=$PWD
tmp=$(mktemp -d "$PWD/.kiyi-build.XXXXXX")
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
export CLANG_MODULE_CACHE_PATH="$tmp/modules"
unset KIYI_SIGN_WITH_KEYCHAIN KIYI_UPDATE_PUBLIC_KEY KIYI_UPDATE_PRIVATE_KEY KIYI_UPDATE_TRACK
Tools/update-dependency.sh "$tmp"
export KIYI_SPARKLE_ARCHIVE="$tmp/Sparkle.tar.xz"
swiftc Tests/FixtureKey.swift -o "$tmp/fixture"
test -d Kiyi.app
swiftc -F "$tmp/sparkle" -Xlinker -rpath -Xlinker "$tmp/sparkle" \
    Sources/Updater.swift Tests/UpdateTracks.swift -o "$tmp/probe"
echo 'let labBuild = "19"' > "$tmp/LabBuild.swift"
swiftc -typecheck -F "$tmp/sparkle" Sources/Updater.swift Tests/UpgradeHost.swift "$tmp/LabBuild.swift"
swiftc -typecheck Tests/UpgradeCleanup.swift
swiftc -typecheck Tests/FirstLaunch.swift
swiftc -typecheck -D SIGNED_UPGRADE -F "$tmp/sparkle" \
    Sources/Updater.swift Tests/UpgradeHost.swift Tests/SignedUpgrade.swift
for track in stable beta; do
    work="$tmp/$track"
    mkdir -p "$work/build"
    cp -R "$root/Tools" "$root/Sources" "$work/"
    ditto "$root/Kiyi.app" "$work/Kiyi.app"
    cd "$work"
    app="$work/Kiyi.app/Contents"
    cp "$root/Info.plist" Info.plist
    for field in KiyiChannel KiyiUpdateTrack; do
        if plutil -extract "$field" raw -o - Info.plist >/dev/null 2>&1; then
            plutil -remove "$field" Info.plist
        fi
    done
    plutil -replace CFBundleShortVersionString -string 1.5 Info.plist
    plutil -replace CFBundleVersion -string 20 Info.plist
    version=1.5
    feed=appcast.xml
    if [[ "$track" == beta ]]; then
        plutil -insert KiyiUpdateTrack -string beta Info.plist
        version=1.5-beta.20
        feed=appcast-beta.xml
        if Tools/require-stable.sh >/dev/null 2>&1; then exit 1; fi
    fi
    export KIYI_UPDATE_TRACK="$track"
    cp Info.plist "$app/Info.plist"
    keys=$("$tmp/fixture")
    export KIYI_UPDATE_PUBLIC_KEY="${keys%%$'\n'*}"
    secret="${keys#*$'\n'}"
    unset keys
    Tools/update-build.sh "$app" "$work/build"
    python3 "$root/Tests/dependencies.py" --app "$work/Kiyi.app" --sparkle-license "$tmp/sparkle/LICENSE"
    "$tmp/probe" "$app/Info.plist" "$track"
    codesign -fs - "$work/Kiyi.app"
    codesign --verify --deep --strict "$work/Kiyi.app"
    zip="Kiyi-$version-arm64.zip"
    ditto -ck --keepParent Kiyi.app "$zip"
    KIYI_UPDATE_PRIVATE_KEY="$secret" Tools/appcast.sh "$zip"
    test -s "$feed"
    if [[ "$track" == stable ]]; then
        python3 "$root/Tests/staged-release.py" "$work" "$zip"
    fi
    sed 's/<title>/<title>modified /g' "$feed" > modified.xml
    if cmp -s "$feed" modified.xml; then exit 1; fi
    if printf '%s\n' "$secret" | "$tmp/sparkle/bin/sign_update" --verify --ed-key-file - modified.xml >/dev/null 2>&1; then
        echo "Modified feed passed signature verification" >&2
        exit 1
    fi
    if [[ "$track" == beta ]]; then
        if KIYI_UPDATE_TRACK=stable KIYI_UPDATE_PRIVATE_KEY="$secret" Tools/appcast.sh "$zip" >/dev/null 2>&1; then
            echo "Beta archive entered stable pipeline" >&2
            exit 1
        fi
    fi
    # A renamed archive must fail even in the opposite release checkout.
    if [[ "$track" == beta ]]; then
        cp "$zip" "$tmp/stable/Kiyi-1.5-arm64.zip"
        if (cd "$tmp/stable" && KIYI_UPDATE_TRACK=stable python3 Tools/update_policy.py archive Kiyi-1.5-arm64.zip) >/dev/null 2>&1; then
            echo "Renamed beta archive accepted as stable" >&2
            exit 1
        fi
    fi
    echo "OK: signed $track feed and archive"
    unset secret KIYI_UPDATE_TRACK
done
