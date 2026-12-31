#!/usr/bin/env python3
"""Run only on a fresh, private GitHub macOS desktop with preverified inputs."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import plistlib
import runpy
import re
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Thread
from time import monotonic, sleep

ROOT = Path(__file__).resolve().parents[1]
APP_ID = "local.kiyi.desktop"
VERSIONS = {"24": "1.5.3", "25": "1.5.4", "26": "1.7.0", "28": "1.8.0"}
DEFAULT_PAIR = "24-25"
STABLE_FEED = "https://github.com/4Noyis/kiyi/releases/latest/download/appcast.xml"
PROBE_ID = "local.kiyi.signedprobe"
SERVER = "http://127.0.0.1:39071/"


def private_runner(env, platform, event):
    # Pin the private test repository by immutable ID, independent of renames.
    repo = event.get("repository", {})
    return (platform == "darwin" and env.get("GITHUB_ACTIONS") == "true"
            and env.get("RUNNER_ENVIRONMENT") == "github-hosted"
            and env.get("RUNNER_ARCH") == "ARM64"
            and env.get("GITHUB_REPOSITORY_ID") == "1511862632"
            and repo.get("id") == 1511862632 and repo.get("private") is True
            and repo.get("full_name") == env.get("GITHUB_REPOSITORY")
            and env.get("GITHUB_EVENT_NAME") == "push")


def builds(pair):
    if pair not in (DEFAULT_PAIR, "25-26", "26-28"):
        raise SystemExit("Expected 24-25, 25-26 or 26-28")
    return pair.split("-")


def archive(build):
    return f"Kiyi-{VERSIONS[build]}-arm64.zip"


def check_release(info, build):
    if (info.get("CFBundleIdentifier") != APP_ID or info.get("CFBundleVersion") != build
            or info.get("CFBundleShortVersionString") != VERSIONS[build]
            or "KiyiChannel" in info or "KiyiUpdateTrack" in info
            or info.get("SUFeedURL") != STABLE_FEED or not info.get("SUPublicEDKey")):
        raise SystemExit("Unexpected package")


def check_probe(info, pair):
    # The original 24-25 controller predates the pair selector.
    if (info.get("CFBundleIdentifier") != PROBE_ID or info.get("TestURL") != SERVER
            or info.get("TestPair", DEFAULT_PAIR) != pair):
        raise SystemExit("Unexpected upgrade probe")


def run(*args):
    subprocess.run(args, check=True, timeout=120)


def team(path):
    details = subprocess.check_output(["codesign", "-dvv", path], stderr=subprocess.STDOUT)
    match = re.search(rb"^TeamIdentifier=([A-Z0-9]{10})$", details, re.MULTILINE)
    if not match:
        raise SystemExit("Expected a team-signed bundle")
    return match[1]


def verify(app, build):
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    check_release(info, build)
    run("codesign", "--verify", "--deep", "--strict", app)
    run("xcrun", "stapler", "validate", app)
    run("spctl", "--assess", "--type", "execute", "--verbose", app)
    run("syspolicy_check", "distribution", app)
    return info


def clean_install(packages, root, target):
    # Exercise the target before installing the previous version on this runner.
    app = root / "Kiyi.app"
    run("ditto", "-xk", packages / archive(target), root)
    verify(app, target)
    launch = root / "launch"
    run("swiftc", ROOT / "Tests/FirstLaunch.swift", "-o", launch)
    run("defaults", "write", APP_ID, "SUEnableAutomaticChecks", "-bool", "false")
    run("defaults", "write", APP_ID, "connectOnLaunch", "-bool", "false")
    run(launch, app, target)
    # The entry point refuses to run with an existing preferences domain.
    run("defaults", "delete", APP_ID)
    print(f"OK: clean extraction, Gatekeeper and first launch of build {target}")


def test(packages, root, pair):
    source, target = builds(pair)
    update = archive(target)
    app = root / "Kiyi.app"
    run("ditto", "-xk", packages / archive(source), root)
    first = verify(app, source)
    source_team = team(app)
    launch = root / "launch"
    run("swiftc", ROOT / "Tests/FirstLaunch.swift", "-o", launch)
    run("defaults", "write", APP_ID, "profile", "-string", "light")
    run("defaults", "write", APP_ID, "SUEnableAutomaticChecks", "-bool", "false")
    run("defaults", "write", APP_ID, "connectOnLaunch", "-bool", "false")
    run(launch, app, source)
    events = root / "events"
    requests = []

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            name = self.path.partition("?")[0]
            if name not in ("/appcast.xml", "/" + update):
                self.send_error(404)
                return
            data = (packages / name[1:]).read_bytes()
            requests.append(name)
            self.send_response(200)
            self.send_header("Content-Type", "application/zip" if name.endswith(".zip") else "application/xml")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    run("ditto", "-xk", packages / "Probe.zip", root)
    with ThreadingHTTPServer(("127.0.0.1", 39071), Handler) as server:
        probe = root / "Probe.app"
        contents = probe / "Contents"
        check_probe(plistlib.loads((contents / "Info.plist").read_bytes()), pair)
        frameworks = contents / "Frameworks"
        helper = frameworks / "Sparkle.framework/Versions/B/Autoupdate"
        if team(probe) != source_team or team(helper) != source_team:
            raise SystemExit("The app, probe and installer must have the same team")
        if not os.access(helper, os.X_OK):
            raise SystemExit("The installer is not executable")
        run("codesign", "--verify", "--strict", helper)
        run("codesign", "--verify", "--strict", "--deep", probe)
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            run("open", "-n", "-g", probe)
            deadline = monotonic() + 90
            while monotonic() < deadline:
                log = events.read_text() if events.exists() else ""
                if "ERROR" in log or "relaunch verified" in log:
                    break
                sleep(0.25)
        finally:
            server.shutdown()
    print(log, flush=True)
    expected = [f"host {source}", "found stable", "download", "extracting", "installing",
                f"host {target}", "relaunch verified"]
    if ("ERROR" in log or [line for line in log.splitlines() if line in expected] != expected
            or not {"/appcast.xml", "/" + update}.issubset(requests)):
        subprocess.run(["/usr/bin/log", "show", "--last", "100s", "--style", "compact",
                        "--info", "--predicate", 'process == "Autoupdate" OR process == "Updater" OR '
                        '(process == "Probe" AND subsystem CONTAINS[c] "sparkle")'], timeout=30)
        raise SystemExit("Signed upgrade did not complete")
    second = verify(app, target)
    if team(app) != source_team:
        raise SystemExit("Developer ID team changed")
    if first["SUPublicEDKey"] != second["SUPublicEDKey"]:
        raise SystemExit("Update key changed")
    run("ditto", "-xk", packages / update, root / "expected")
    manifest = runpy.run_path(str(ROOT / "Tools/test-upgrade.py"))["manifest"]
    if manifest(root / "expected/Kiyi.app") != manifest(app):
        raise SystemExit("Installed files differ from signed target")
    run(launch, app, target)
    if subprocess.check_output(["defaults", "read", APP_ID, "profile"]).strip() != b"light":
        raise SystemExit("Profile changed")
    print(f"OK: notarized {source} to {target}, profile retained and both signed apps launched")


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3):
        raise SystemExit("Usage: test-signed-upgrade.py PACKAGES [24-25|25-26|26-28]")
    pair = sys.argv[2] if len(sys.argv) == 3 else DEFAULT_PAIR
    _, target = builds(pair)
    packages = Path(sys.argv[1]).resolve()
    event = os.getenv("GITHUB_EVENT_PATH")
    if not event or not private_runner(os.environ, sys.platform, json.loads(Path(event).read_text())):
        raise SystemExit("Use a private disposable GitHub-hosted Apple silicon Mac")
    if subprocess.run(["defaults", "read", APP_ID], capture_output=True).returncode == 0:
        raise SystemExit("Existing preferences found")
    with TemporaryDirectory(dir=os.environ["RUNNER_TEMP"]) as temp:
        clean_install(packages, Path(temp), target)
    with TemporaryDirectory(dir=os.environ["RUNNER_TEMP"]) as temp:
        test(packages, Path(temp), pair)
