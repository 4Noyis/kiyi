#!/usr/bin/env python3
"""Keep the release source, signed bundle, feed and archive on one track."""
import base64
import os
import plistlib
import re
import sys
from pathlib import Path
from zipfile import ZipFile

RELEASES = "https://github.com/4Noyis/kiyi/releases/"
FEEDS = {
    "stable": RELEASES + "latest/download/appcast.xml",
    "beta": RELEASES + "download/beta/appcast-beta.xml",
}
IDENTITY = ("CFBundleIdentifier", "CFBundleVersion", "CFBundleShortVersionString",
            "LSMinimumSystemVersion", "KiyiUpdateTrack")


def check(data, track):
    if "KiyiChannel" in data:
        sys.exit("Private preview builds cannot use a release track.")
    if track not in FEEDS or ("KiyiUpdateTrack" in data and data["KiyiUpdateTrack"] != "beta"):
        sys.exit("Unknown update track")
    if data.get("KiyiUpdateTrack", "stable") != track:
        sys.exit("Update track differs from source")
    if "SUFeedURL" in data and data["SUFeedURL"] != FEEDS[track]:
        sys.exit("Update feed differs from source track")
    if (data["CFBundleIdentifier"] != "local.kiyi.desktop"
            or not re.fullmatch(r"[0-9]+(?:\.[0-9]+){1,2}", data["CFBundleShortVersionString"])
            or not re.fullmatch("[1-9][0-9]*", data["CFBundleVersion"])):
        sys.exit("Release identity or version differs from source requirements")


def configuration(track):
    key = os.environ["KIYI_UPDATE_PUBLIC_KEY"]
    decoded = base64.b64decode(key, validate=True)
    if len(decoded) != 32 or not any(decoded):
        sys.exit("Invalid Sparkle public key")
    return dict(SUPublicEDKey=key, SUFeedURL=FEEDS[track], SUVerifyUpdateBeforeExtraction=True,
                SURequireSignedFeed=True, SURequireFeedBundleIdentifier=True,
                SUSignedFeedFailureExpirationInterval=0, SUAllowsPackageUpdates=False)


def main(action, *inputs):
    source = plistlib.loads(Path("Info.plist").read_bytes())
    track = os.environ.get("KIYI_UPDATE_TRACK", "stable")
    if action == "stable" and track != "stable":
        sys.exit("Production only accepts the stable update track")
    check(source, track)
    if action == "stable":
        for path in inputs:
            bundle = plistlib.loads(Path(path).read_bytes())
            check(bundle, track)
            if any(source.get(k) != bundle.get(k) for k in IDENTITY):
                sys.exit("Bundle differs from source")
        return
    if action not in ("configure", "package", "archive") or len(inputs) != 1:
        sys.exit("Expected configure, package or archive and one path")
    path = Path(inputs[0])
    if action == "archive":
        with ZipFile(path) as archive:
            name = "Kiyi.app/Contents/Info.plist"
            if archive.namelist().count(name) != 1:
                sys.exit("Expected one application plist")
            bundle = plistlib.loads(archive.read(name))
    else:
        bundle = plistlib.loads(path.read_bytes())
    check(bundle, track)
    if any(source.get(k) != bundle.get(k) for k in IDENTITY):
        sys.exit("Bundle differs from source")
    settings = configuration(track)
    if action == "configure":
        if any(k.startswith("SU") for k in bundle):
            sys.exit("Build updates from a clean plist")
        path.write_bytes(plistlib.dumps({**bundle, **settings}, sort_keys=False))
        return
    if any(type(bundle.get(k)) is not type(v) or bundle[k] != v for k, v in settings.items()):
        sys.exit("Missing or incorrect update configuration")
    version = source["CFBundleShortVersionString"]
    if track == "beta":
        version += "-beta." + source["CFBundleVersion"]
    if action == "archive" and path.name != f"Kiyi-{version}-arm64.zip":
        sys.exit("Unexpected release archive name")
    print(version)


if __name__ == "__main__":
    main(*sys.argv[1:])
