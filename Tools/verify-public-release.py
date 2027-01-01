"""Verify the public stable downloads without credentials, extraction or installation."""
import hashlib
from pathlib import Path
import re
import runpy
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
STAGED = runpy.run_path(str(ROOT / "Tools/verify-staged-release.py"))
require = STAGED["require"]
BASE = "https://github.com/4Noyis/kiyi/releases"
# Stable Sparkle verification key from the independently verified build 28.
PUBLIC_KEY = "zvBgkrvE1Xuu7sny9FgHsMR9IvyjhjtusVB3JFH06SQ="


def release_pin(root):
    # The source plist may already describe the next preview.
    cask = (root / "Casks/kiyi.rb").read_text()
    version, = re.findall(r'^  version "(\d+\.\d+(?:\.\d+)?)"$', cask, re.M)
    digest, = re.findall(r'^  sha256 "([a-f0-9]{64})"$', cask, re.M)
    notes = (root / "docs/releases" / f"{version}.md").read_text()
    match = re.fullmatch(r"# Kıyı " + re.escape(version) + r" \(build ([1-9][0-9]*)\)", notes.splitlines()[0])
    require(match and digest in notes.splitlines(), "Release notes and cask disagree")
    return version, match[1], digest


def verify_public(pin, fetch=STAGED["fetch_public"], key=PUBLIC_KEY):
    version, build, digest = pin
    info = dict(CFBundleIdentifier="local.kiyi.desktop", CFBundleVersion=build,
                CFBundleShortVersionString=version, LSMinimumSystemVersion="14.0")
    with TemporaryDirectory() as directory:
        folder = Path(directory)
        archive = folder / f"Kiyi-{version}-arm64.zip"
        checksum = folder / (archive.name + ".sha256")
        feed = folder / "appcast.xml"
        latest = folder / "latest.xml"
        for file, limit in [(checksum, 256), (feed, 65536), (archive, 64 * 1024 * 1024)]:
            fetch(f"{BASE}/download/v{version}/{file.name}", file, limit)
        require(checksum.read_bytes() == f"{digest}  {archive.name}\n".encode(),
                "Published checksum differs from release pin")
        require(hashlib.sha256(archive.read_bytes()).hexdigest() == digest,
                "Published ZIP differs from release pin")
        STAGED["verify_signatures"](feed, info, archive, key, folder)
        fetch(f"{BASE}/latest/download/appcast.xml", latest, 65536)
        require(latest.read_bytes() == feed.read_bytes(), "Latest feed differs from signed release")
    print(f"Public ZIP, checksum and signed feeds verified for {version} (build {build})")


if __name__ == "__main__":
    verify_public(release_pin(ROOT))
