#!/bin/bash
# Exercise private distribution with disposable fixtures and no Apple credentials.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/Tools" "$tmp/Kiyi.app/Contents/MacOS" "$tmp/mock"
cp Tools/notarize-preview.sh Tools/preview_cask.py Tools/link_preview.py "$tmp/Tools/"
cp Info.plist "$tmp/"
cd "$tmp"
export KIYI_TEAM_ID=ABCDE12345 KIYI_NOTARY_PROFILE=test
export KIYI_SIGNING_ID=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
original_path=$PATH
export PATH="$tmp/mock:$PATH"
export IMAGE=Kiyi-1.4-Preview-18-arm64.dmg
export CALLS="$tmp/calls"
export STATUS='In Progress'
plutil -replace CFBundleIdentifier -string local.kiyi.desktop Info.plist
plutil -replace CFBundleShortVersionString -string 1.4 Info.plist
plutil -replace CFBundleVersion -string 18 Info.plist
plutil -replace LSMinimumSystemVersion -string 14.0 Info.plist
plutil -replace KiyiChannel -string Preview Info.plist
cp Info.plist Kiyi.app/Contents/
cat > Tools/preview-dmg.sh <<'MOCK'
#!/bin/bash
mkdir dist
echo sample > "dist/$IMAGE"
MOCK
cat > mock/security <<'MOCK'
#!/bin/bash
echo "1) $KIYI_SIGNING_ID Developer ID Application: Test ($KIYI_TEAM_ID)"
MOCK
cat > mock/codesign <<'MOCK'
#!/bin/bash
if [[ "$*" == *" -R "* ]]; then
    [[ "$*" == *" -R =identifier "* ]] || exit 1
    [[ "$*" == *'certificate leaf[subject.OU] = "ABCDE12345"'* ]] || exit 1
fi
if [[ $1 == -dvvv ]]; then
    echo "TeamIdentifier=${TEAM:-$KIYI_TEAM_ID}"
    echo "Authority=Developer ID Application: Test"
    echo "Timestamp=Test"
fi
MOCK
cat > mock/xcrun <<'MOCK'
#!/bin/bash
set -eu
echo "$1 $2" >> "$CALLS"
case "$1 $2" in
    "notarytool submit") echo '{"id":"test-id"}' ;;
    "notarytool info") printf '{"id":"test-id","status":"%s","name":"%s"}\n' "$STATUS" "$IMAGE" ;;
    "notarytool log") printf '{"sha256":"%s"}\n' "${DIGEST:-$(awk '{print $1}' prepared.sha256)}" ;;
    "stapler staple") echo ticket >> "$3" ;;
    "stapler validate") grep -q ticket "$3" ;;
    *) exit 1 ;;
esac
MOCK
cat > mock/hdiutil <<'MOCK'
#!/bin/bash
set -eu
case "$1" in
    attach)
        [[ $5 == -mountpoint && -d $6 ]] || exit 1
        mkdir -p "$6/Kiyi.app/Contents"
        cp Info.plist "$6/Kiyi.app/Contents/"
        ln -s /Applications "$6/Applications"
        if [[ ${STALE:-0} == 1 ]]; then
            plutil -replace CFBundleVersion -string 17 "$6/Kiyi.app/Contents/Info.plist"
        fi ;;
    detach)
        unlink "$2/Applications"
        unlink "$2/Kiyi.app/Contents/Info.plist"
        rmdir "$2/Kiyi.app/Contents" "$2/Kiyi.app" ;;
    verify) ;;
    *) exit 1 ;;
esac
MOCK
printf '#!/bin/bash\nexit 0\n' > mock/lipo
printf '#!/bin/bash\nexit "${DENY:-0}"\n' > mock/spctl
chmod +x mock/* Tools/preview-dmg.sh
reject() {
    if "$@" >/dev/null 2>&1; then
        echo "Unexpected success: $*" >&2
        exit 1
    fi
}
script=./Tools/notarize-preview.sh
plutil -remove KiyiChannel Info.plist
reject "$script" prepare
cp Kiyi.app/Contents/Info.plist Info.plist
"$script" prepare
reject "$script" prepare
prepared="dist/private-Kiyi-1.4-Preview-18/$IMAGE"
mv "$prepared" "$prepared.original"
echo changed > "$prepared"
reject "$script" submit
mv "$prepared.original" "$prepared"
reject env TEAM=OTHER12345 "$script" submit
"$script" submit
reject "$script" submit
[[ $(grep -c 'notarytool submit' calls) == 1 ]] || exit 1
reject "$script" finish
reject env STATUS=Invalid "$script" finish
export STATUS=Accepted
reject env DIGEST=wrong "$script" finish
if grep -q stapler calls; then exit 1; fi
final=Kiyi-1.4-Preview-18-notarized-arm64.dmg
reject env DENY=1 "$script" finish
[[ ! -e dist/$final ]] || exit 1
"$script" finish
(cd dist && shasum -a 256 -c "$final.sha256")
reject "$script" finish
mkdir 'disk #1'
cp "dist/$final" "dist/$final.sha256" 'disk #1/'
cask=./Tools/preview_cask.py
reject env KIYI_TEAM_ID=OTHER12345 python3 "$cask" 'disk #1'
reject env STALE=1 python3 "$cask" 'disk #1'
reject env DENY=1 python3 "$cask" 'disk #1'
python3 "$cask" 'disk #1'
rb='disk #1/Casks/kiyi-preview.rb'
ruby -c "$rb"
if [[ ${KIYI_TEST_HOMEBREW:-0} == 1 ]]; then
    (cd 'disk #1' && PATH="$original_path" HOMEBREW_DEVELOPER=1 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_INSTALL_FROM_API=1 brew ruby -e 'require "cask/cask_loader"; c = Cask::CaskLoader.from_content(File.read("Casks/kiyi-preview.rb")); abort unless c.token == "kiyi-preview" && c.url.to_s.start_with?("file:///") && c.artifacts.one? && c.artifacts.first.source.to_s.end_with?("Kiyi.app"); puts [c.token, c.version, c.sha256]')
fi
grep -Fq "disk%20%231/$final" "$rb"
grep -Fq "$(awk '{print $1}' "dist/$final.sha256")" "$rb"
reject python3 "$cask" 'disk #1'
python3 - <<'PYTEST'
from zipfile import ZipFile
with ZipFile('dist/Kiyi-Site.zip', 'w') as fixture:
    fixture.writestr('Kiyi-Website.html', '<a class="pill cta" href="#download">Download</a>')
    fixture.writestr('Kiyi-Docs.html', 'Docs')
PYTEST
web=(python3 Tools/link_preview.py --output dist --notarized-dmg-sha256)
reject "${web[@]}" wrong
"${web[@]}" "$(awk '{print $1}' "dist/$final.sha256")"
grep -Fq "href=\"$final\"" dist/Kiyi-Website.html
unzip -p dist/Kiyi-Site.zip Kiyi-Website.html | grep 'href="#download"' >/dev/null
echo damaged >> "dist/$final"
reject python3 "$cask"
echo 'OK: private notarization and local cask guards'
