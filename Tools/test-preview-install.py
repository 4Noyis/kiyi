#!/usr/bin/env python3
"""Rehearse a quarantined DMG install without launching or replacing any live app."""
import argparse
import hashlib
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from time import time
import uuid

from preview_cask import verify_image


def run(*command):
    subprocess.run(command, check=True)


def verify_copy(app):
    mark = f"0083;{int(time()):x};KiyiTest;{uuid.uuid4()}"
    run("xattr", "-w", "com.apple.quarantine", mark, app)
    run("codesign", "--verify", "--deep", "--strict", app)
    run("spctl", "--assess", "--type", "execute", "--verbose", app)



def verify_standalone(image, installed, root):
    # An outer DMG ticket is not a ticket stapled to the standalone app.
    bundle = root / "Kiyi.app"
    run("ditto", installed, bundle)
    run("xcrun", "stapler", "staple", bundle)
    run("xcrun", "stapler", "validate", bundle)
    archive = root / image.with_suffix(".zip").name
    run("ditto", "-ck", "--sequesterRsrc", "--keepParent", bundle, archive)
    unpacked = root / "unpacked"
    run("ditto", "-xk", archive, unpacked)
    app = unpacked / "Kiyi.app"
    run("xcrun", "stapler", "validate", app)
    verify_copy(app)
    run("syspolicy_check", "distribution", app)
    # Stapling adds Contents/CodeResources. The signed _CodeSignature/CodeResources
    # and every other original file must stay byte-for-byte identical.
    def entries(bundle):
        return {file.relative_to(bundle): file.read_bytes()
                for file in bundle.rglob("*") if file.is_file()}
    original, extracted = entries(installed), entries(app)
    ticket = Path("Contents/CodeResources")
    if ticket not in original and not extracted.pop(ticket, None):
        raise SystemExit("Standalone ticket missing")
    if original != extracted:
        raise SystemExit("App contents changed during standalone packaging")
    return archive


def rehearse(directory, digest, export):
    with TemporaryDirectory(prefix="kiyi-install-") as scratch:
        root = Path(scratch)
        target = root / "Applications"
        target.mkdir()
        app = target / "Kiyi.app"
        # Reproduce a download quarantine attribute on a disposable copy only.
        image, *_ = verify_image(directory, digest, copy_to=app)
        verify_copy(app)
        incoming = root / "Kiyi.app"
        verify_image(directory, digest, copy_to=incoming)
        previous = root / "previous.app"
        app.rename(previous)
        incoming.rename(app)
        run("diff", "-qr", previous / "Contents", app / "Contents")
        verify_copy(app)
        archive = verify_standalone(image, app, root)
        app.rename(root / "removed.app")
        if any(target.iterdir()):
            raise SystemExit("Unexpected files left in temporary Applications")
        if export:
            package = directory / archive.name
            data = archive.read_bytes()
            with package.open("xb") as output:
                output.write(data)
            with Path(f"{package}.sha256").open("x") as checksum:
                checksum.write(f"{hashlib.sha256(data).hexdigest()}  {package.name}\n")
        print(f"OK: isolated copy, same-build replacement and removal of {image.name}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("sha256")
    parser.add_argument("--export", action="store_true", help="Save the separately stapled ZIP")
    args = parser.parse_args()
    rehearse(args.directory.resolve(), args.sha256, args.export)
