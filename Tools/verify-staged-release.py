#!/usr/bin/env python3
"""Check an existing stable ZIP and feed on macOS without signing or publishing."""
import argparse
import base64
import hashlib
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
from tempfile import TemporaryDirectory
import xml.etree.ElementTree as ET
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
NS = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def check_feed(feed, info, archive):
    payload, marker, suffix = feed.partition(b"<!-- sparkle-signatures:")
    signature = re.fullmatch(rb"\s*edSignature: (\S+)\s+length: (\d+)\s*-->\s*", suffix)
    require(marker and signature and int(signature[2]) == len(payload), "Invalid signed feed boundary")
    channel, = ET.fromstring(payload).findall("channel")
    item, = channel.findall("item")
    file, = item.findall("enclosure")
    version = info["CFBundleShortVersionString"]
    expected = f"https://github.com/4Noyis/kiyi/releases/download/v{version}/{archive.name}"
    require(channel.findtext(NS + "bundleIdentifier") == info["CFBundleIdentifier"]
            and item.findtext(NS + "version") == info["CFBundleVersion"]
            and item.findtext(NS + "shortVersionString") == version
            and item.findtext(NS + "minimumSystemVersion") == info["LSMinimumSystemVersion"]
            and item.findtext(NS + "hardwareRequirements") == "arm64"
            and item.find(NS + "channel") is None
            and file.get("url") == expected
            and file.get("length") == str(archive.stat().st_size), "Stable feed metadata mismatch")
    return payload, signature[1].decode("ascii"), file.attrib[NS + "edSignature"]


def run(*args):
    subprocess.run(args, cwd=ROOT, check=True)


def verify_signatures(feed, info, archive, key, temp):
    payload, feed_sig, zip_sig = check_feed(feed.read_bytes(), info, archive)
    body = temp / "signed.xml"
    body.write_bytes(payload)
    for sig in (feed_sig, zip_sig):
        require(len(base64.b64decode(sig, validate=True)) == 64, "Invalid signature length")
    run("swift", "Tools/VerifySignatures.swift", key, body, feed_sig, archive, zip_sig)


def fetch_public(url, dest, size):
    # Disable curl configuration and cookies so a maintainer session cannot mask a private asset.
    run("curl", "-q", "--fail", "--silent", "--show-error", "--location",
        "--proto", "=https", "--proto-redir", "=https", "--max-redirs", "5",
        "--max-time", "120", "--max-filesize", str(size), "--output", dest, url)


def check_public(version, archive, checksum, feed, fetch=fetch_public):
    base = "https://github.com/4Noyis/kiyi/releases"
    assets = [(f"{base}/download/v{version}/{file.name}", file)
              for file in (archive, checksum, feed)]
    assets.append((f"{base}/latest/download/appcast.xml", feed))
    with TemporaryDirectory() as directory:
        for index, (url, local) in enumerate(assets):
            target = Path(directory) / str(index)
            fetch(url, target, local.stat().st_size)
            require(target.read_bytes() == local.read_bytes(), f"Public file mismatch at {url}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--team", required=True)
    parser.add_argument("--check-public", action="store_true",
                        help="Also compare anonymous GitHub downloads and the latest signed feed")
    args = parser.parse_args()
    require(re.fullmatch("[A-Z0-9]{10}", args.team), "Expected Developer ID team identifier")
    folder = args.folder.resolve()
    info = plistlib.loads((ROOT / "Info.plist").read_bytes())
    version = info["CFBundleShortVersionString"]
    archive = folder / f"Kiyi-{version}-arm64.zip"
    checksum = folder / (archive.name + ".sha256")
    feed = folder / "appcast.xml"
    require({p.name for p in folder.iterdir()} == {archive.name, checksum.name, feed.name}
            and all(p.is_file() and not p.is_symlink() for p in folder.iterdir()),
            "Stage only the ZIP, its checksum and appcast.xml")
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    guide = (ROOT / "docs/install.md").read_text()
    require(checksum.read_text() == f"{digest}  {archive.name}\n" and f"`{digest}`" in guide,
            "Archive checksum differs from the sidecar or reviewed installation guide")
    require(os.environ.get("KIYI_UPDATE_TRACK", "stable") == "stable", "Stable track required")
    with ZipFile(archive) as package:
        names = package.namelist()
        require(len(names) == len(set(names)) and all(
            name.startswith("Kiyi.app/") and ".." not in Path(name).parts for name in names
        ), "Unexpected archive layout")
    run(sys.executable, "Tools/update_policy.py", "archive", archive)
    key = os.environ["KIYI_UPDATE_PUBLIC_KEY"]
    with TemporaryDirectory() as directory:
        temp = Path(directory)
        verify_signatures(feed, info, archive, key, temp)
        run("ditto", "-xk", archive, temp)
        app = temp / "Kiyi.app"
        run("codesign", "--verify", "--strict", "--deep", "-R",
            f'=anchor apple generic and certificate leaf[subject.OU] = "{args.team}"', app)
        for name in ("Kiyi", "ciadpi"):
            binary = app / "Contents/MacOS" / name
            require(subprocess.check_output(["lipo", "-archs", binary]).strip() == b"arm64",
                    f"Unexpected architecture for {name}")
        run("xcrun", "stapler", "validate", app)
        run("spctl", "--assess", "--type", "execute", "--verbose", app)
        run("syspolicy_check", "distribution", app)
        for name in ("Kiyi-LICENSE", "LICENSE", "kavl-LICENSE", "Sparkle-LICENSE"):
            require((app / "Contents/Resources" / name).stat().st_size > 0, f"Empty notice: {name}")
    if args.check_public:
        check_public(version, archive, checksum, feed)
        print("All three public assets and the latest feed match the verified files")
    print(f"Verified {archive.name} and signed appcast for build {info['CFBundleVersion']}")


if __name__ == "__main__":
    main()
