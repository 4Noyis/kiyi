# Local performance checks

Run `python3 -B Tests/bench_test.py` from the repository root to check the calculations with synthetic data. These tests use no sockets or app processes.

## Compare two revisions

1. On a Mac in a graphical session, build the offline app with `./factory.sh`. Keep loopback port 18749 free.
2. Run `python3 Tests/Bench.py` with the menu panel closed. Record the commit and output, including the macOS version, architecture and build.
3. Repeat under the same power and background load conditions. Alternate the baseline and candidate at least three times each, using the same benchmark script. Compare the median of each metric across runs and inspect the individual maxima for stalls.

## Read the output

- **Engine startup** measures 20 launches through the first successful SOCKS5 greeting. A refused connection adds a 5 ms retry delay, limiting timing precision.
- **Handshake** measures 500 sequential loopback connections on the last engine, including TCP setup, greeting and close. The batch time includes timing overhead. For both distributions, p95 uses nearest rank, the 19th of 20 or 475th of 500 sorted observations. The maximum catches delays beyond p95.
- **Idle resources** cover the engine for 15 seconds after a 3-second warm-up and a disposable menu app with the proxy off for 60 seconds after a 5-second warm-up. AppKit launch time is a single observation.
- **CPU** combines user and system time as a percentage of one core. The average covers the full window. The peak is the busiest roughly one-second interval, adjusted for actual elapsed time. Multiple cores can exceed 100%. RSS and physical footprint report median and maximum MiB after the initial counter reading.

For the optional Light and Power load test, see [Recovery and stability testing](recovery.md#additional-optional-tests). It uses the same resource counters. These local checks cannot establish remote connection quality or battery life.
