#!/usr/bin/env python3
"""Prepare a machine-local Homebrew cask for a verified private preview."""
import hashlib
import os
import plistlib
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def verify_contents(image, team, copy_to=None):
    mount = Path(tempfile.mkdtemp())
    attached = False
    try:
        subprocess.run(["hdiutil", "attach", "-readonly", "-nobrowse", "-noautoopen",
                        "-mountpoint", mount, image], check=True)
        attached = True
        app = mount / "Kiyi.app"
        if app.is_symlink() or os.readlink(mount / "Applications") != "/Applications":
            raise SystemExit("Unexpected disk layout.")
        requirement = (f'identifier "local.kiyi.desktop" and anchor apple generic '
                       f'and certificate leaf[subject.OU] = "{team}"')
        subprocess.run(["codesign", "--verify", "--strict", "--deep", "-R",
                        "=" + requirement, app], check=True)
        if (app / "Contents/Info.plist").read_bytes() != (ROOT / "Info.plist").read_bytes():
            raise SystemExit("Disk image contains a different preview.")
        for binary in ("Kiyi", "ciadpi"):
            subprocess.run(["lipo", app / "Contents/MacOS" / binary, "-verify_arch",
                            "arm64"], check=True)
        subprocess.run(["spctl", "--assess", "--type", "execute", app], check=True)
        if copy_to is not None:
            subprocess.run(["ditto", app, copy_to], check=True)
    finally:
        if attached:
            subprocess.run(["hdiutil", "detach", mount], check=True)
        if mount.exists():
            mount.rmdir()


def verify_image(directory, expected_digest=None, *, copy_to=None):
    info = plistlib.loads((ROOT / "Info.plist").read_bytes())
    version, build = info["CFBundleShortVersionString"], info["CFBundleVersion"]
    if (info.get("KiyiChannel") != "Preview"
            or info["CFBundleIdentifier"] != "local.kiyi.desktop"
            or info["LSMinimumSystemVersion"] != "14.0"
            or not re.fullmatch(r"[0-9]+\.[0-9]+(?:\.[0-9]+)?", version)
            or not re.fullmatch("[0-9]+", build)):
        raise SystemExit("Expected a macOS 14 Kıyı preview.")
    team = os.environ.get("KIYI_TEAM_ID", "")
    if not re.fullmatch("[A-Z0-9]{10}", team):
        raise SystemExit("Set KIYI_TEAM_ID.")
    image = directory / f"Kiyi-{version}-Preview-{build}-notarized-arm64.dmg"
    if image.is_symlink() or not image.is_file():
        raise SystemExit("Missing notarized preview disk image.")
    digest = hashlib.sha256(image.read_bytes()).hexdigest()
    if expected_digest is not None and digest != expected_digest.lower():
        raise SystemExit("Image does not match the trusted checksum.")
    if Path(f"{image}.sha256").read_text().strip() != f"{digest}  {image.name}":
        raise SystemExit("Preview checksum mismatch.")
    requirement = (f'identifier "local.kiyi.desktop.preview.dmg" and anchor apple generic '
                   f'and certificate leaf[subject.OU] = "{team}"')
    subprocess.run(["codesign", "--verify", "--strict", "-R", "=" + requirement, image], check=True)
    subprocess.run(["xcrun", "stapler", "validate", image], check=True)
    subprocess.run(["spctl", "--assess", "--type", "open", "--context",
                    "context:primary-signature", image], check=True)
    verify_contents(image, team, copy_to)
    return image, digest, version, build


def prepare(directory):
    image, digest, version, build = verify_image(directory)
    target = directory / "Casks" / "kiyi-preview.rb"
    target.parent.mkdir(exist_ok=True)
    with target.open("x", encoding="utf-8") as output:
        output.write(f'''cask "kiyi-preview" do
  version "{version},{build}"
  sha256 "{digest}"

  url "{image.as_uri()}"
  name "Kıyı"
  desc "Menu bar app for a local Discord proxy"
  homepage "https://github.com/4Noyis/kiyi"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Kiyi.app"
end
''')
    print(target)


if __name__ == "__main__":
    if len(sys.argv) > 2:
        raise SystemExit("Usage: Tools/preview_cask.py [directory containing the notarized DMG]")
    prepare(Path(sys.argv[1]).resolve() if len(sys.argv) == 2 else ROOT / "dist")
