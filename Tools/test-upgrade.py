#!/usr/bin/env python3
"""Run the real Sparkle installer on disposable, separately identified Kıyı builds."""
import os
import hashlib
from pathlib import Path
import plistlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import shutil
import subprocess
from tempfile import TemporaryDirectory
from threading import Thread
from time import monotonic, sleep
import uuid

ROOT = Path(__file__).resolve().parents[1]


def run(*cmd, **kwargs):
    return subprocess.run(cmd, check=True, **kwargs)


def manifest(bundle):
    result = {}
    for file in bundle.rglob("*"):
        name = file.relative_to(bundle)
        if file.is_symlink():
            result[name] = ("link", os.readlink(file))
        elif file.is_file():
            result[name] = ("file", file.stat().st_mode & 0o111, hashlib.sha256(file.read_bytes()).digest())
        elif file.is_dir():
            result[name] = ("directory",)
    return result


def check(track, work, sparkle, keygen):
    work.mkdir()
    downloads = work / "feed"
    downloads.mkdir()
    requests = []
    feed = "appcast-beta.xml" if track == "beta" else "appcast.xml"
    archive = "Kiyi-1.5-test20.zip"

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            name = self.path.partition("?")[0]
            if name not in ("/" + feed, "/" + archive):
                self.send_error(404)
                return
            requests.append(name)
            data = (downloads / name[1:]).read_bytes()
            self.send_response(200)
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Content-Type", "application/zip" if name.endswith(".zip") else "application/xml")
            self.end_headers()
            self.wfile.write(data)

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    prefix = f"http://127.0.0.1:{server.server_port}/"
    identifier = f"local.kiyi.upgradetest.{track}.u{uuid.uuid4().hex}"
    public, secret = run(keygen, stdout=subprocess.PIPE).stdout.splitlines()
    for folder in ("Tools", "Sources"):
        shutil.copytree(ROOT / folder, work / folder)
    shutil.copyfile(ROOT / "Tests/UpgradeHost.swift", work / "Sources/App.swift")
    env = dict(os.environ, KIYI_UPDATE_PUBLIC_KEY=public.decode(), KIYI_UPDATE_TRACK=track)

    def compile_version(version, number, location):
        build = work / ("build-" + number)
        build.mkdir()
        app = location / "Kiyi.app"
        run("ditto", ROOT / "Kiyi.app", app)
        contents = app / "Contents"
        info = plistlib.loads((ROOT / "Info.plist").read_bytes())
        info.pop("KiyiChannel", None)
        info.pop("KiyiUpdateTrack", None)
        if track == "beta":
            info["KiyiUpdateTrack"] = "beta"
        info.update(CFBundleShortVersionString=version, CFBundleVersion=number)
        plist = contents / "Info.plist"
        for file in (work / "Info.plist", plist):
            file.write_bytes(plistlib.dumps(info))
        (work / "Sources/LabBuild.swift").write_text(f'let labBuild = "{number}"\n')
        run("Tools/update-build.sh", contents, build, cwd=work, env=env)
        info = plistlib.loads(plist.read_bytes())
        info.update(CFBundleIdentifier=identifier, CFBundleName="Kiyi Upgrade Test",
                    SUFeedURL=prefix + feed, SUEnableAutomaticChecks=False,
                    NSAppTransportSecurity={"NSAllowsLocalNetworking": True})
        plist.write_bytes(plistlib.dumps(info))
        run("codesign", "-fs", "-", app)
        run("codesign", "--verify", "--deep", "--strict", app)
        return app

    app = compile_version("1.5", "19", work)
    target = compile_version("1.5.1", "20", work / "target")
    executable = Path("Contents/MacOS/Kiyi")
    if (app / executable).read_bytes() == (target / executable).read_bytes():
        raise SystemExit("Fixture executables must differ")
    expected_files = manifest(target)
    run("ditto", "-ck", "--keepParent", target, downloads / archive)
    options = ["--channel", "beta"] if track == "beta" else []
    run(sparkle / "bin/generate_appcast", "--ed-key-file", "-", "--download-url-prefix",
        prefix, *options, downloads, input=secret + b"\n")
    run(sparkle / "bin/sign_update", "--verify", "--ed-key-file", "-",
        downloads / feed, input=secret + b"\n")
    if track == "beta":
        wrong = work / "wrong"
        wrong.mkdir()
        shutil.copyfile(downloads / archive, wrong / archive)
        run(sparkle / "bin/generate_appcast", "--ed-key-file", "-", "--download-url-prefix",
            prefix, wrong, input=secret + b"\n")
        run(sparkle / "bin/sign_update", "--verify", "--ed-key-file", "-",
            wrong / feed, input=secret + b"\n")
    del secret
    events = work / "events"

    def launch():
        try:
            run("open", "-n", "-g", app)
            deadline = monotonic() + 90
            while monotonic() < deadline:
                log = events.read_text() if events.exists() else ""
                if "ERROR" in log or "relaunch verified" in log:
                    return log
                sleep(0.25)
            raise SystemExit("Timed out waiting for the update host")
        finally:
            run(work.parent / "cleanup", identifier, app)

    with server:
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            if track == "beta":
                original = manifest(app)
                valid_feed = (downloads / feed).read_bytes()
                shutil.copyfile(wrong / feed, downloads / feed)
                rejection = launch()
                if ("local.kiyi.updates" not in rejection or "/" + archive in requests
                        or "/" + feed not in requests or manifest(app) != original):
                    raise SystemExit(f"Unexpected outcome for untagged beta item: {rejection}")
                print("OK: beta rejected signed untagged update before archive download", flush=True)
                (downloads / feed).write_bytes(valid_feed)
                requests.clear()
                events.unlink()
            log = launch()
        finally:
            server.shutdown()
    print(track, log, flush=True)
    expected = ["started 19", "found " + track, "download", "extracting",
                "installing", "started 20", "relaunch verified"]
    if ([line for line in log.splitlines() if line in expected] != expected
            or "ERROR" in log or not {"/" + feed, "/" + archive}.issubset(requests)
            or manifest(app) != expected_files):
        raise SystemExit(f"Failed {track} upgrade")
    run("codesign", "--verify", "--deep", "--strict", app)
    print(f"OK: {track} signed update, replacement, relaunch and preferences", flush=True)


if __name__ == "__main__":
    os.umask(0o077)
    for key in ("KIYI_UPDATE_PUBLIC_KEY", "KIYI_UPDATE_PRIVATE_KEY", "KIYI_UPDATE_TRACK"):
        os.environ.pop(key, None)
    if not (ROOT / "Kiyi.app").is_dir():
        raise SystemExit("Build an offline preview with ./factory.sh first.")
    with TemporaryDirectory(dir=ROOT, prefix=".kiyi-build.") as tmp:
        scratch = Path(tmp)
        os.environ["CLANG_MODULE_CACHE_PATH"] = str(scratch / "modules")
        run(ROOT / "Tools/update-dependency.sh", scratch)
        os.environ["KIYI_SPARKLE_ARCHIVE"] = str(scratch / "Sparkle.tar.xz")
        run("swiftc", ROOT / "Tests/UpgradeCleanup.swift", "-o", scratch / "cleanup")
        keygen = scratch / "fixture"
        run("swiftc", ROOT / "Tests/FixtureKey.swift", "-o", keygen)
        for name in ("stable", "beta"):
            check(name, scratch / name, scratch / "sparkle", keygen)
