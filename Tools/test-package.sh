#!/bin/bash
# Exercise release control flow without a certificate, credentials or network.
set -euo pipefail
cd "$(dirname "$0")/.."
unset KIYI_SIGN_WITH_KEYCHAIN KIYI_UPDATE_TRACK
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/Tools" "$tmp/mock"
cp Tools/{package,require-stable,appcast,update-build}.sh "$tmp/Tools/"
cp Tools/update_policy.py "$tmp/Tools/"
ditto Kiyi.app "$tmp/Kiyi.app"
cd "$tmp"
mkdir -p Kiyi.app/Contents/Frameworks/Sparkle.framework/Versions/B
plist=Kiyi.app/Contents/Info.plist
python3 - "$plist" <<'PYTHON'
from pathlib import Path
import plistlib, sys
path = Path(sys.argv[1])
data = plistlib.loads(path.read_bytes())
path.write_bytes(plistlib.dumps({k: v for k, v in data.items()
                                 if not k.startswith("SU") and k != "KiyiUpdateTrack"}))
PYTHON
plutil -replace CFBundleShortVersionString -string 1.0 "$plist"
for tool in xcrun codesign spctl; do
    cat > "mock/$tool" <<'MOCK'
#!/bin/bash
echo "$1 $2" >> calls.log
if [[ "$1" == notarytool ]]; then
    printf '{"status":"%s"}\n' "$MOCK_STATUS"
fi
MOCK
    chmod +x "mock/$tool"
done
export PATH="$tmp/mock:/usr/bin:/bin"
for tool in xcrun codesign spctl; do
    test "$(command -v "$tool")" = "$tmp/mock/$tool"
done
export KIYI_UPDATE_PUBLIC_KEY=QUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUE= KIYI_DEVELOPER_ID='Developer ID Application: Mock' KIYI_NOTARY_PROFILE=fixture
# Check each production boundary in the sandbox before simulating approval.
# This account never needs real signing material or access to Apple's services.
export MOCK_STATUS=Accepted KIYI_UPDATE_PRIVATE_KEY=fixture
export KIYI_SPARKLE_ARCHIVE="$tmp/no-network"
reject() {
    local reason
    if reason=$("$@" 2>&1); then
        echo "Unexpectedly accepted: $1" >&2
        exit 1
    fi
    case "$reason" in
        *preview*|*"differs from source"*) ;;
        *) echo "Unexpected rejection reason: $reason" >&2; exit 1 ;;
    esac
    test ! -f calls.log
    test ! -d dist
}
reason=$(KIYI_SIGN_WITH_KEYCHAIN=1 Tools/appcast.sh fixture.zip 2>&1 || true)
[[ "$reason" == "Ambiguous signing key source" ]] || exit 1
plutil -replace KiyiChannel -string RC2 "$plist"
cp "$plist" Info.plist
reject Tools/package.sh
reject Tools/update-build.sh Kiyi.app/Contents "$tmp"
reject Tools/require-stable.sh
reject Tools/appcast.sh fixture.zip
plutil -remove KiyiChannel Info.plist
reject Tools/package.sh
ditto -c -k --keepParent Kiyi.app fixture.zip
reject Tools/appcast.sh fixture.zip
plutil -remove KiyiChannel "$plist"
plutil -replace CFBundleVersion -string mismatched "$plist"
reject Tools/package.sh
cp Info.plist "$plist"
python3 Tools/update_policy.py configure "$plist"
unset KIYI_UPDATE_PRIVATE_KEY KIYI_SPARKLE_ARCHIVE
echo "RC source, RC bundle, preview appcast and stale build rejected before signing."

if MOCK_STATUS=Invalid Tools/package.sh; then
    echo "Rejected submission incorrectly passed" >&2
    exit 1
fi
grep -q '^notarytool submit' calls.log
if grep -q '^stapler' calls.log || test -d dist; then
    echo "Rejected submission reached the packaging stage" >&2
    exit 1
fi
MOCK_STATUS=Accepted Tools/package.sh
grep -q '^stapler validate' calls.log
test -s dist/Kiyi-1.0-arm64.zip.sha256
echo "Release control flow passed with mocked Apple tools."
