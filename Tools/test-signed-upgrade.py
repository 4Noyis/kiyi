#!/usr/bin/env python3
"""Run only on a fresh, private GitHub macOS desktop with preverified inputs."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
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
UPDATE = "Kiyi-1.5.4-arm64.zip"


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
    if (info["CFBundleIdentifier"] != APP_ID or info["CFBundleVersion"] != build
            or "KiyiChannel" in info or "KiyiUpdateTrack" in info):
        raise SystemExit("Unexpected package")
    run("codesign", "--verify", "--deep", "--strict", app)
    run("xcrun", "stapler", "validate", app)
    run("spctl", "--assess", "--type", "execute", "--verbose", app)
    run("syspolicy_check", "distribution", app)
    return info


def clean_install(packages, root):
    # Exercise the target before installing the previous version on this runner.
    app = root / "Kiyi.app"
    run("ditto", "-xk", packages / UPDATE, root)
    info = verify(app, "25")
    if info["CFBundleShortVersionString"] != "1.5.4":
        raise SystemExit("Unexpected clean install version")
    launch = root / "launch"
    run("swiftc", ROOT / "Tests/FirstLaunch.swift", "-o", launch)
    run("defaults", "write", APP_ID, "SUEnableAutomaticChecks", "-bool", "false")
    run("defaults", "write", APP_ID, "connectOnLaunch", "-bool", "false")
    run(launch, app, "25")
    # The entry point refuses to run with an existing preferences domain.
    run("defaults", "delete", APP_ID)
    print("OK: clean extraction, Gatekeeper and first launch of build 25")


def test(packages, root):
    app = root / "Kiyi.app"
    run("ditto", "-xk", packages / "Kiyi-1.5.3-arm64.zip", root)
    first = verify(app, "24")
    launch = root / "launch"
    run("swiftc", ROOT / "Tests/FirstLaunch.swift", "-o", launch)
    run("defaults", "write", APP_ID, "profile", "-string", "light")
    run("defaults", "write", APP_ID, "SUEnableAutomaticChecks", "-bool", "false")
    run("defaults", "write", APP_ID, "connectOnLaunch", "-bool", "false")
    run(launch, app, "24")
    events = root / "events"
    requests = []

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            name = self.path.partition("?")[0]
            if name not in ("/appcast.xml", "/" + UPDATE):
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
        frameworks = contents / "Frameworks"
        helper = frameworks / "Sparkle.framework/Versions/B/Autoupdate"
        if team(probe) != team(app) or team(helper) != team(app):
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
    expected = ["host 24", "found stable", "download", "extracting", "installing",
                "host 25", "relaunch verified"]
    if ("ERROR" in log or [line for line in log.splitlines() if line in expected] != expected
            or not {"/appcast.xml", "/" + UPDATE}.issubset(requests)):
        subprocess.run(["/usr/bin/log", "show", "--last", "100s", "--style", "compact",
                        "--info", "--predicate", 'process == "Autoupdate" OR process == "Updater" OR '
                        '(process == "Probe" AND subsystem CONTAINS[c] "sparkle")'], timeout=30)
        raise SystemExit("Signed upgrade did not complete")
    second = verify(app, "25")
    if first["SUPublicEDKey"] != second["SUPublicEDKey"]:
        raise SystemExit("Update key changed")
    run("ditto", "-xk", packages / UPDATE, root / "expected")
    manifest = runpy.run_path(str(ROOT / "Tools/test-upgrade.py"))["manifest"]
    if manifest(root / "expected/Kiyi.app") != manifest(app):
        raise SystemExit("Installed files differ from signed target")
    run(launch, app, "25")
    if subprocess.check_output(["defaults", "read", APP_ID, "profile"]).strip() != b"light":
        raise SystemExit("Profile changed")
    print("OK: notarized 24 to 25, profile retained and both signed apps launched")


if __name__ == "__main__":
    if (os.getenv("GITHUB_ACTIONS") != "true" or os.getenv("RUNNER_ENVIRONMENT") != "github-hosted"
            or os.getenv("GITHUB_REPOSITORY") != "4Noyis/kiyi" or sys.platform != "darwin"):
        raise SystemExit("Use a disposable GitHub-hosted Mac")
    if subprocess.run(["defaults", "read", APP_ID], capture_output=True).returncode == 0:
        raise SystemExit("Existing preferences found")
    with TemporaryDirectory(dir=os.environ["RUNNER_TEMP"]) as temp:
        clean_install(Path(sys.argv[1]).resolve(), Path(temp))
    with TemporaryDirectory(dir=os.environ["RUNNER_TEMP"]) as temp:
        test(Path(sys.argv[1]).resolve(), Path(temp))
