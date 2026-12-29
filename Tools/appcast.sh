#!/bin/bash
set -euo pipefail
set +x
case "${KIYI_SIGN_WITH_KEYCHAIN:-0}" in
    0) : "${KIYI_UPDATE_PRIVATE_KEY:?Supply the Sparkle EdDSA private key to this step only}" ;;
    1) [[ -z "${KIYI_UPDATE_PRIVATE_KEY:-}" ]] || { echo "Ambiguous signing key source" >&2; exit 1; } ;;
    *) echo "Invalid Keychain mode" >&2; exit 1 ;;
esac
: "${KIYI_UPDATE_PUBLIC_KEY:?Supply the release public key}"
key="${KIYI_UPDATE_PRIVATE_KEY:-}"
unset KIYI_UPDATE_PRIVATE_KEY
zip=${1:?Supply a signed and notarized Kiyi app ZIP}
track=${KIYI_UPDATE_TRACK-stable}
feed_name=appcast.xml
if [[ "$track" == beta ]]; then
    feed_name=appcast-beta.xml
fi
output=${2:-"$(dirname "$zip")/$feed_name"}
[[ "$(basename "$output")" == "$feed_name" ]] || exit 1
filename=$(basename "$zip")
[[ "$filename" =~ ^[a-zA-Z0-9._-]+\.zip$ ]] || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [[ "$track" == stable ]]; then Tools/require-stable.sh; fi
mkdir "$tmp/archive"
cp "$zip" "$tmp/archive/$filename"
version=$(python3 Tools/update_policy.py archive "$tmp/archive/$filename")
Tools/update-dependency.sh "$tmp"
prefix="https://github.com/4Noyis/kiyi/releases/download/v$version/"
feed="$tmp/archive/$feed_name"
bin="$tmp/sparkle/bin"
if [[ "${KIYI_SIGN_WITH_KEYCHAIN:-0}" == 1 ]]; then
    account="4Noyis.kiyi.$track"
    public=$("$bin/generate_keys" --account "$account" -p)
    [[ "$public" == "$KIYI_UPDATE_PUBLIC_KEY" ]] || { echo "Keychain public key mismatch" >&2; exit 1; }
fi
with_signing_key() {
    local tool=$1
    shift
    if [[ "${KIYI_SIGN_WITH_KEYCHAIN:-0}" == 1 ]]; then
        "$bin/$tool" --account "$account" "$@"
    else
        printf '%s\n' "$key" | "$bin/$tool" --ed-key-file - "$@"
    fi
}
args=(--download-url-prefix "$prefix")
if [[ "$track" == beta ]]; then args+=(--channel beta); fi
with_signing_key generate_appcast "${args[@]}" "$tmp/archive"
with_signing_key sign_update --verify "$feed"
signature=$(python3 - "$feed" "$prefix$filename" "$track" <<'PY'
import plistlib, sys, xml.etree.ElementTree as ET
ns = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
channel = ET.parse(sys.argv[1]).find("channel")
with open("Info.plist", "rb") as f:
    bundle = plistlib.load(f)
item, = channel.findall("item")
file = item.find("enclosure")
expected = ["beta"] if sys.argv[3] == "beta" else []
if ([e.text for e in item.findall(ns + "channel")] != expected
        or channel.findtext(ns + "bundleIdentifier") != bundle["CFBundleIdentifier"]
        or item.findtext(ns + "version") != bundle["CFBundleVersion"]
        or file.get("url") != sys.argv[2]):
    sys.exit("Unexpected appcast contents")
if not file.get(ns + "edSignature"):
    sys.exit("Missing archive signature. Check the Sparkle signing key pair.")
print(file.attrib[ns + "edSignature"])
PY
)
with_signing_key sign_update --verify "$zip" "$signature"
cp "$feed" "$output"
