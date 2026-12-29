"""Exercise soak provenance without opening sockets or launching any process."""
import hashlib
import io
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import check


class SoakFixture(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.engine = Path(tmp.name) / "ciadpi"
        self.engine.write_bytes(b"original")
        self.engine.chmod(0o700)
        common = "-i socks5://127.0.0.1 -i http://127.0.0.1 -p 18748 --split 1+s"
        self.lines = [common, common + " --disorder 3+s"]

    def test_rebuild_preserves_both_profiles_and_orphan_check(self):
        launches = []

        def inspect(args):
            snapshot = Path(args[0])
            self.assertNotEqual(snapshot, self.engine)
            self.assertEqual(snapshot.stat().st_mode & 0o777, 0o500)
            self.assertEqual(snapshot.read_bytes(), b"original")
            launches.append(snapshot)
            if len(launches) == 1:
                self.engine.write_bytes(b"replacement")

        log = io.StringIO()
        with patch.object(check, "test_profile", inspect), patch.object(check, "test_orphan", inspect), redirect_stdout(log):
            check.run_profiles(str(self.engine), self.lines, 18754, 6)
        self.assertEqual(launches, [launches[0]] * 3)
        self.assertFalse(launches[0].exists())
        digest = hashlib.sha256(b"original").hexdigest()
        for name in ("Light", "Power"):
            self.assertIn(f"Starting {name} on loopback port 18754 for 3s SHA-256={digest}", log.getvalue())

    def test_duplicate_or_reversed_profiles_rejected(self):
        for lines in ([self.lines[0]] * 2, [self.lines[1]] * 2, self.lines[::-1]):
            with self.assertRaisesRegex(RuntimeError, "Light followed by Power"):
                check.run_profiles(str(self.engine), lines, 18754, 6)

    def test_modified_snapshot_aborts_before_power(self):
        def modify(args):
            snapshot = Path(args[0])
            snapshot.chmod(0o700)
            snapshot.write_bytes(b"tampered")

        with patch.object(check, "test_profile", side_effect=modify) as profile, patch.object(check, "test_orphan") as orphan:
            with self.assertRaisesRegex(RuntimeError, "snapshot changed"), redirect_stdout(io.StringIO()):
                check.run_profiles(str(self.engine), self.lines, 18754, 6)
        profile.assert_called_once()
        orphan.assert_not_called()
        self.assertFalse(Path(profile.call_args[0][0][0]).exists())

    def test_ordinary_run_uses_supplied_engine(self):
        with patch.object(check, "test_profile") as profile, patch.object(check, "test_orphan") as orphan:
            check.run_profiles(str(self.engine), self.lines, 18748, 0)
        self.assertEqual(profile.call_count, 2)
        for call in profile.call_args_list + orphan.call_args_list:
            self.assertEqual(call[0][0][0], str(self.engine))


if __name__ == "__main__":
    unittest.main()
