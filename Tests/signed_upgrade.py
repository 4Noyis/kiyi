#!/usr/bin/env python3
"""Offline checks only. No release archives, signing identities or app launches."""
from pathlib import Path
import runpy
import shutil
import subprocess
from tempfile import TemporaryDirectory
import unittest

ROOT = Path(__file__).resolve().parents[1]
upgrade = runpy.run_path(str(ROOT / "Tools/test-signed-upgrade.py"))


class SignedUpgradeTests(unittest.TestCase):
    def test_pairs(self):
        self.assertEqual(upgrade["DEFAULT_PAIR"], "24-25")
        for pair, versions in (("24-25", ("1.5.3", "1.5.4")), ("25-26", ("1.5.4", "1.7.0")),
                               ("26-28", ("1.7.0", "1.8.0"))):
            builds = upgrade["builds"](pair)
            self.assertEqual(builds, pair.split("-"))
            for build, version in zip(builds, versions):
                self.assertEqual(upgrade["archive"](build), f"Kiyi-{version}-arm64.zip")
                info = dict(CFBundleIdentifier="local.kiyi.desktop", CFBundleVersion=build,
                            CFBundleShortVersionString=version, SUPublicEDKey="fixture",
                            SUFeedURL="https://github.com/4Noyis/kiyi/releases/latest/download/appcast.xml")
                upgrade["check_release"](info, build)
                without_feed = info.copy()
                del without_feed["SUFeedURL"]
                with self.assertRaises(SystemExit):
                    upgrade["check_release"](without_feed, build)
                for change in (dict(SUFeedURL="https://example.org/appcast.xml"),
                               dict(CFBundleIdentifier="local.kiyi.other"), dict(CFBundleVersion="27"),
                               dict(CFBundleShortVersionString=version + ".0"), dict(SUPublicEDKey=""),
                               dict(KiyiChannel="preview"), dict(KiyiUpdateTrack="beta")):
                    with self.subTest(build=build, change=change), self.assertRaises(SystemExit):
                        upgrade["check_release"]({**info, **change}, build)
        for invalid in ("", "24-26", "26-25", "25-25", "25-26-beta", "26-27", "27-28", "28-26", "26-28-beta"):
            with self.assertRaises(SystemExit):
                upgrade["builds"](invalid)

    def test_private_runner(self):
        allowed = upgrade["private_runner"]
        env = dict(GITHUB_ACTIONS="true", RUNNER_ENVIRONMENT="github-hosted", RUNNER_ARCH="ARM64",
                   GITHUB_REPOSITORY_ID="1511862632", GITHUB_REPOSITORY="owner/rehearsal", GITHUB_EVENT_NAME="push")
        repo = dict(id=1511862632, private=True, full_name=env["GITHUB_REPOSITORY"])
        event = dict(repository=repo)
        self.assertTrue(allowed(env, "darwin", event))
        self.assertFalse(allowed(env, "linux", event))
        self.assertFalse(allowed(env, "darwin", {}))
        for field in env:
            self.assertFalse(allowed({**env, field: "other"}, "darwin", event))
        for change in (dict(private=False), dict(id=1), dict(full_name="owner/other")):
            self.assertFalse(allowed(env, "darwin", dict(repository={**repo, **change})))

    def test_reject_old_preview_version(self):
        info = dict(CFBundleIdentifier="local.kiyi.desktop", CFBundleVersion="26",
                    CFBundleShortVersionString="1.6", SUPublicEDKey="fixture", SUFeedURL=upgrade["STABLE_FEED"])
        with self.assertRaises(SystemExit):
            upgrade["check_release"](info, "26")

    def test_probe(self):
        info = dict(CFBundleIdentifier="local.kiyi.signedprobe", TestURL="http://127.0.0.1:39071/")
        upgrade["check_probe"](info, "24-25")
        upgrade["check_probe"](dict(info, TestPair="25-26"), "25-26")
        upgrade["check_probe"](dict(info, TestPair="26-28"), "26-28")
        with self.assertRaises(SystemExit):
            upgrade["check_probe"](dict(info, TestPair="25-26"), "26-28")
        for change in ({}, dict(TestPair="24-25"), dict(TestPair="25-26", TestURL="http://example.org/"),
                       dict(TestPair="25-26", CFBundleIdentifier="local.kiyi.desktop")):
            with self.assertRaises(SystemExit):
                upgrade["check_probe"]({**info, **change}, "25-26")

    @unittest.skipUnless(shutil.which("swiftc"), "requires Swift")
    def test_controller(self):
        # Compile only the pair selector, without Sparkle or the app entry point.
        with TemporaryDirectory() as temp:
            main = Path(temp) / "main.swift"
            main.write_text(r"""
            precondition(SignedUpgradePair("24-26") == nil)
            for (selection, source, target) in [
                ("24-25", ("24", "1.5.3"), ("25", "1.5.4")),
                ("25-26", ("25", "1.5.4"), ("26", "1.7.0")),
                ("26-28", ("26", "1.7.0"), ("28", "1.8.0"))
            ] {
                let pair = SignedUpgradePair(selection)!
                precondition(pair.source == source && pair.target == target)
                let base = "https://github.com/4Noyis/kiyi/releases/download"
                let url = "\(base)/v\(target.1)/Kiyi-\(target.1)-arm64.zip"
                precondition(pair.accepts(channel: nil, build: target.0, url: url))
                precondition(!pair.accepts(channel: "beta", build: target.0, url: url))
                precondition(!pair.accepts(channel: "stable", build: target.0, url: url))
                precondition(!pair.accepts(channel: nil, build: source.0, url: url))
                precondition(!pair.accepts(channel: nil, build: target.0, url: url + "?other"))
                precondition(!pair.accepts(channel: nil, build: target.0, url: nil))
            }
            """)
            binary = Path(temp) / "check"
            subprocess.run(["swiftc", "-module-cache-path", Path(temp) / "modules",
                            ROOT / "Tests/SignedUpgrade.swift", main, "-o", binary], check=True)
            subprocess.run([binary], check=True)


if __name__ == "__main__":
    unittest.main()
