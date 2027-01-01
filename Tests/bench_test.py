"""Deterministic benchmark checks. No apps, network, clocks or load required."""
from contextlib import redirect_stdout
from io import StringIO
import unittest
from unittest.mock import Mock, patch

import Bench


class LatencyTests(unittest.TestCase):
    def test_nearest_rank_preserves_outliers(self):
        starts = list(range(20, 0, -1))
        self.assertEqual(Bench.latency_summary(starts), (10.5, 19, 20))
        self.assertEqual(starts[0], 20)
        self.assertEqual(Bench.latency_summary([1] * 475 + [10] * 25), (1, 1, 10))
        self.assertEqual(Bench.latency_summary([1] * 474 + [10] * 26), (1, 10, 10))
        self.assertEqual(Bench.latency_summary([2]), (2, 2, 2))

    def test_engine_report_separates_startup_from_handshakes(self):
        clock = Mock()
        clock.monotonic.side_effect = [0, .01] * 19 + [0, .05, 0, .5]
        durations = [100_000] * 475 + [250_000] * 25
        clock.monotonic_ns.side_effect = [t for d in durations for t in (0, d)]
        output = StringIO()
        with patch.object(Bench, "time", clock), patch.object(Bench, "socket"), \
                patch.object(Bench.sp, "Popen") as launch, patch.object(Bench, "sample") as sample, \
                patch.object(Bench, "handshake") as handshake, redirect_stdout(output):
            Bench.bench_engine("observer")
        self.assertEqual(handshake.call_count, 520)
        self.assertEqual(launch.return_value.wait.call_count, 20)
        sample.assert_called_once_with("observer", launch.return_value, 15)
        report = output.getvalue()
        self.assertIn("20 engine starts: median 10.0 ms", report)
        self.assertIn("Engine startup: p95 10.0 ms, max 50.0 ms", report)
        self.assertIn("500 local handshakes in 0.500s", report)
        self.assertIn("Handshake: median 0.100 ms, p95 0.100 ms, max 0.250 ms", report)

    def test_invalid_timings(self):
        for values in ([], [-1], [float("nan")], [1, float("inf")]):
            with self.subTest(values=values), self.assertRaises(ValueError):
                Bench.latency_summary(values)


class ObserverTests(unittest.TestCase):
    def run_sample(self, report, status=(None, None)):
        child = Mock(pid=123)
        child.poll.side_effect = status
        output = StringIO()
        with patch.object(Bench.sp, "check_output", return_value=report), redirect_stdout(output):
            Bench.sample("observer", child, 2, "loopback load")
        return output.getvalue()

    def test_unequal_intervals_and_peak(self):
        # The first interval uses two cores. The second is longer and idle.
        report = "ready\n10 5 0 0\n20 25 1048576 2097152\n50 25 3145728 4194304\n"
        output = self.run_sample(report)
        self.assertIn("2s loopback load: CPU 50.000% of one core", output)
        self.assertIn("Peak interval CPU: 200.000%", output)
        self.assertIn("RSS: median 2.0 MiB, max 3.0 MiB", output)
        self.assertIn("Physical footprint: median 3.0 MiB, max 4.0 MiB", output)

    def test_incomplete_or_corrupt_samples(self):
        for row in ("", "bad", "2 1 1", "2 1 1 1 1", "2 1 -1 1", "1 1 1 1", "2 0 1 1"):
            report = f"ready\n1 1 1 1\n{row}\n3 3 1 1\n"
            with self.subTest(row=row), self.assertRaises(RuntimeError):
                self.run_sample(report)
        valid = "ready\n1 1 1 1\n2 2 1 1\n3 3 1 1\n"
        for report in ("", valid.replace("ready", "wrong"), valid + "4 4 1 1\n"):
            with self.assertRaises(RuntimeError):
                self.run_sample(report)
        for status in ((1,), (None, 1)):
            with self.assertRaises(RuntimeError):
                self.run_sample(valid, status)


if __name__ == "__main__":
    unittest.main()
