"""Offline checks for dependency pins, source changes and bundled notices."""
import argparse
import hashlib
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
ENGINE = ROOT / "Vendor/byedpi"
BYEDPI = "306b65d4acb3d9b1bb253974867287fb677b13be"
ENGINE_DIGEST = "a736ecc991161e3a9644a5174dd03a3dbc7467e32af8d97e8f184e65d85e224f"
SPARKLE = "2.11.1"
SPARKLE_DIGEST = "d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98"


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def source_digest(directory):
    digest = hashlib.sha256()
    for path in sorted(directory.rglob("*")):
        if path.suffix in (".h", ".c") or path.name == "LICENSE":
            require(path.is_file() and not path.is_symlink(), f"Unexpected source entry: {path}")
            digest.update(path.relative_to(directory).as_posix().encode() + b"\0")
            digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def check_pins():
    actual = source_digest(ENGINE)
    require(actual == ENGINE_DIGEST, f"Review ByeDPI source and notice changes. Local digest: {actual}")
    notices = (ROOT / "docs/third-party.md").read_text()
    require(f"github.com/hufrea/byedpi/tree/{BYEDPI})" in notices, "ByeDPI revision mismatch")
    for page in ("docs/third-party.md", "docs/updates.md"):
        tag = f"[Sparkle {SPARKLE}](https://github.com/sparkle-project/Sparkle/releases/tag/{SPARKLE})"
        require(tag in (ROOT / page).read_text(), f"Sparkle release mismatch in {page}")
    script = (ROOT / "Tools/update-dependency.sh").read_text()
    base = "https://github.com/sparkle-project/Sparkle/releases/download/"
    urls = re.findall(r"https://\S+", script)
    require(urls == [f"{base}{SPARKLE}/Sparkle-{SPARKLE}.tar.xz"], "Sparkle download mismatch")
    hashes = re.findall(r"'([0-9a-f]{64})  Sparkle\.tar\.xz'\s*\|\s*shasum -a 256 -c -", script)
    require(hashes == [SPARKLE_DIGEST], "Sparkle checksum mismatch")
    # Check this repository's checkout steps, excluding vendored upstream workflows.
    workflows = (ROOT / ".github/workflows").glob("*.y*ml")
    pins = set()
    for workflow in workflows:
        refs = re.findall(r"^\s*-?\s*uses:[ \t]*actions/checkout@(\S+)", workflow.read_text(), re.M)
        require(all(re.fullmatch("[0-9a-f]{40}", ref) for ref in refs),
                f"Expected checkout pinned by commit in {workflow.name}")
        pins.update(refs)
    require(len(pins) == 1, "Expected one shared actions/checkout revision")


def check_bundle(app, sparkle_license):
    contents = app / "Contents"
    resources = contents / "Resources"
    header, end, _ = (ENGINE / "kavl.h").read_bytes().partition(b"*/\n")
    require(end and b"Attractive Chaos" in header, "Missing kavl notice")
    expected = {
        "Kiyi-LICENSE": (ROOT / "LICENSE").read_bytes(),
        "LICENSE": (ENGINE / "LICENSE").read_bytes(),
        "kavl-LICENSE": header + end,
    }
    framework = contents / "Frameworks/Sparkle.framework"
    if sparkle_license:
        require(framework.is_dir(), "Expected Sparkle framework")
        expected["Sparkle-LICENSE"] = sparkle_license.read_bytes()
    else:
        require(not framework.exists(), "Supply --sparkle-license for an update-enabled build")
        require(not (resources / "Sparkle-LICENSE").exists(), "Unexpected Sparkle notice")
    for name, data in expected.items():
        path = resources / name
        require(data.strip() and path.is_file() and not path.is_symlink() and path.read_bytes() == data,
                f"Missing or altered notice: {name}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, help="Also verify notices in this app bundle")
    parser.add_argument("--sparkle-license", type=Path, help="Upstream LICENSE from the verified archive")
    args = parser.parse_args()
    if args.sparkle_license and not args.app:
        parser.error("--sparkle-license requires --app")
    check_pins()
    if args.app:
        check_bundle(args.app, args.sparkle_license)
    print("Dependency checks passed" + (" including bundled notices" if args.app else ""))
