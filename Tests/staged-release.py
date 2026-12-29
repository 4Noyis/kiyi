"""Exercise both signatures using the disposable Sparkle stable fixture."""
import os
from pathlib import Path
import plistlib
import runpy
from subprocess import CalledProcessError
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
verify = runpy.run_path(str(ROOT / "Tools/verify-staged-release.py"))["verify_signatures"]
folder = Path(sys.argv[1])
info = plistlib.loads((folder / "Info.plist").read_bytes())
key = os.environ["KIYI_UPDATE_PUBLIC_KEY"]
with TemporaryDirectory() as directory:
    temp = Path(directory)
    feed = temp / "appcast.xml"
    archive = temp / sys.argv[2]
    feed.write_bytes((folder / feed.name).read_bytes())
    archive.write_bytes((folder / archive.name).read_bytes())
    verify(feed, info, archive, key, temp)
    for file in (feed, archive):
        original = file.read_bytes()
        # Keep sizes and XML structure intact to exercise signature verification.
        offset = original.index(b"<title>") + len(b"<title>") if file == feed else 0
        altered = bytearray(original)
        altered[offset] = ord("X") if original[offset] != ord("X") else ord("Y")
        file.write_bytes(altered)
        try:
            verify(feed, info, archive, key, temp)
        except CalledProcessError as error:
            if error.returncode != 1:
                raise
        else:
            raise SystemExit(f"Accepted a modified {file.name}")
        file.write_bytes(original)
    feed.write_bytes(feed.read_bytes().replace(b"github.com", b"example.co"))
    try:
        verify(feed, info, archive, key, temp)
    except SystemExit as error:
        if str(error) != "Stable feed metadata mismatch":
            raise
    else:
        raise SystemExit("Accepted an unapproved download URL")
    print("Staged release checks passed")
