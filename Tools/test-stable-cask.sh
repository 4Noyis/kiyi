#!/bin/bash
# Opt-in network test for a reviewed, pinned ZIP. Never launch the app.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]] || exit 1
[[ $# == 0 || ( $# == 1 && "$1" == --audit ) ]] || { echo "Usage: $0 [--audit]" >&2; exit 1; }
ruby Tests/distribution_metadata.rb
repo=$(brew --repository)
scratch=$(mktemp -d)
scratch=$(cd "$scratch" && pwd -P)
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch"/{home,apps,cache,tmp,tap/Casks}

# Use a fresh clone, separate Caskroom, cache and trust store. Keep the
# developer’s active Homebrew installation and application directory separate.
unset HOMEBREW_CASK_OPTS HOMEBREW_BREW_FILE HOMEBREW_PREFIX HOMEBREW_REPOSITORY HOMEBREW_CELLAR
export HOME="$scratch/home" XDG_CONFIG_HOME="$scratch/home/config" TMPDIR="$scratch/tmp/"
export HOMEBREW_CACHE="$scratch/cache" HOMEBREW_TEMP="$scratch/tmp" HOMEBREW_LOGS="$HOME/logs"
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_AUTOREMOVE=1
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
git clone --quiet --depth 1 --no-local "$repo" "$scratch/prefix"
ruby_dir=Library/Homebrew/vendor/portable-ruby
if [[ -L "$repo/$ruby_dir/current" ]]; then
    version=$(readlink "$repo/$ruby_dir/current")
    [[ "$version" =~ ^[0-9]+[.][0-9]+[.][0-9]+(_[0-9]+)?$ ]] || exit 1
    mkdir -p "$scratch/prefix/$ruby_dir"
    cp -R "$repo/$ruby_dir/$version" "$scratch/prefix/$ruby_dir/"
    ln -s "$version" "$scratch/prefix/$ruby_dir/current"
fi
export PATH="$scratch/prefix/bin:$PATH"
[[ $(brew --prefix) == "$scratch/prefix" && $(brew --caskroom) == "$scratch/prefix/Caskroom" ]] || exit 1

cp Casks/kiyi.rb "$scratch/tap/Casks/"
git -C "$scratch/tap" init --quiet
git -C "$scratch/tap" add Casks/kiyi.rb
git -C "$scratch/tap" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm "Local test"
token=kiyi/rehearsal/kiyi
brew tap kiyi/rehearsal "file://$scratch/tap"
cmp Casks/kiyi.rb "$scratch/prefix/Library/Taps/kiyi/homebrew-rehearsal/Casks/kiyi.rb"
brew trust --cask "$token"
if [[ ${1:-} == --audit ]]; then
    HOMEBREW_DEVELOPER=1 brew audit --cask "$token"
fi
brew fetch --cask "$token"
expected=$(awk -F'"' '/^  version / {print $2}' Casks/kiyi.rb)
app="$scratch/apps/Kiyi.app"
room="$scratch/prefix/Caskroom/kiyi"
mkdir -p "$HOME/Library/Preferences"
pref="$HOME/Library/Preferences/local.kiyi.desktop.plist"
printf 'fixture' > "$pref"
for pass in 1 2; do
    brew install --cask --appdir="$scratch/apps" "$token"
    [[ -d "$app" && ! -L "$app" && $(readlink "$room/$expected/Kiyi.app") == "$app" ]] || exit 1
    [[ $(plutil -extract explicit.appdir raw -o - "$room/.metadata/config.json") == "$scratch/apps" ]] || exit 1
    plist="$app/Contents/Info.plist"
    [[ $(plutil -extract CFBundleIdentifier raw -o - "$plist") == local.kiyi.desktop ]] || exit 1
    [[ $(plutil -extract CFBundleShortVersionString raw -o - "$plist") == "$expected" ]] || exit 1
    xattr -p com.apple.quarantine "$app" >/dev/null
    codesign --verify --strict --deep "$app"
    spctl --assess --type execute "$app"
    xcrun stapler validate "$app"
    brew uninstall --cask "$token"
    [[ ! -e "$app" && ! -L "$app" && $(cat "$pref") == fixture ]] || exit 1
    echo "Passed isolated cask install and removal $pass"
done
