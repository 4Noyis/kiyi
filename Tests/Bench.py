"""Short local performance sample. Does not touch a running Kıyı or Discord."""
import math
import os
from pathlib import Path
import platform
import plistlib
import socket
import statistics
import subprocess as sp
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "Kiyi.app"
ADDR = ("127.0.0.1", 18749)


def command(*args):
    return sp.check_output(args, text=True).strip()


# Compile once before timing. Observe only the launched child. Both CPU counters
# and mach_absolute_time use Mach ticks, including on Apple Silicon.
OBSERVER = r"""
#import <AppKit/AppKit.h>
#include <libproc.h>
#include <mach/mach_time.h>

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    int seconds = atoi(argv[1]);
    int pid;
    puts("ready");
    fflush(stdout);
    if (scanf("%d", &pid) != 1 || pid <= 0) return 2;
    if (seconds == 0) {
        for (int i = 0; i < 1000; ++i) {
            @autoreleasepool {
                NSRunningApplication *app =
                    [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
                if (app.finishedLaunching) {
                    puts("launched");
                    return 0;
                }
                if (app.terminated) return 3;
                NSDate *until = [NSDate dateWithTimeIntervalSinceNow:0.01];
                [[NSRunLoop currentRunLoop] runUntilDate:until];
            }
        }
        return 4;
    }
    for (int i = 0; i <= seconds; ++i) {
        struct rusage_info_v0 sample;
        if (proc_pid_rusage(pid, RUSAGE_INFO_V0, (rusage_info_t *)&sample)) return 5;
        printf("%llu %llu %llu %llu\n", mach_absolute_time(),
               sample.ri_user_time + sample.ri_system_time,
               sample.ri_resident_size, sample.ri_phys_footprint);
        if (i < seconds) sleep(1);
    }
    return 0;
}
"""


def latency_summary(values):
    """Median, nearest-rank p95 and maximum, all in the input unit."""
    if not values or any(not math.isfinite(x) or x < 0 for x in values):
        raise ValueError("Expected finite, nonnegative latency observations")
    ordered = sorted(values)
    return statistics.median(ordered), ordered[math.ceil(0.95 * len(ordered)) - 1], ordered[-1]


def sample(observer, child, seconds, label="idle"):
    if child.poll() is not None:
        raise RuntimeError("Process exited during warm-up")
    report = sp.check_output([observer, str(seconds)], input=str(child.pid),
                             text=True, timeout=seconds + 15)
    lines = report.splitlines()
    if (seconds < 1 or len(lines) != seconds + 2 or lines[0] != "ready"
            or child.poll() is not None):
        raise RuntimeError("Incomplete process sample")
    try:
        records = [tuple(map(int, line.split())) for line in lines[1:]]
    except ValueError as error:
        raise RuntimeError("Invalid process counters") from error
    if any(len(row) != 4 or min(row) < 0 for row in records):
        raise RuntimeError("Invalid process counters")
    ticks, cpu, rss, footprint = zip(*records)
    # Normalize each interval by its actual length, including scheduler delays.
    peak = 0
    for i in range(1, len(records)):
        elapsed, used = ticks[i] - ticks[i - 1], cpu[i] - cpu[i - 1]
        if elapsed <= 0 or used < 0:
            raise RuntimeError("Non-monotonic process counters")
        peak = max(peak, 100 * used / elapsed)
    percent = 100 * (cpu[-1] - cpu[0]) / (ticks[-1] - ticks[0])
    print(f"{seconds}s {label}: CPU {percent:.3f}% of one core (user + system)")
    print(f"Peak interval CPU: {peak:.3f}% of one core")
    for name, values in [("RSS", rss), ("Physical footprint", footprint)]:
        mib = [value / 2**20 for value in values[1:]]
        print(f"{name}: median {statistics.median(mib):.1f} MiB, max {max(mib):.1f} MiB")


def start_menu(observer, bundle):
    # Start the observer first so its own startup is excluded from the timing.
    with sp.Popen([observer, "0"], stdin=sp.PIPE, stdout=sp.PIPE, text=True) as watcher:
        if watcher.stdout.readline().strip() != "ready":
            raise RuntimeError("Launch observer did not start")
        started = time.monotonic()
        child = sp.Popen([bundle / "Contents/MacOS/Kiyi"])
        try:
            try:
                output, _ = watcher.communicate(str(child.pid) + "\n", timeout=12)
            except sp.TimeoutExpired:
                watcher.kill()
                watcher.wait()
                output = ""
            elapsed = 1000 * (time.monotonic() - started)
            if output.strip() == "launched":
                print(f"AppKit launch: {elapsed:.1f} ms (single observation, proxy off)")
            else:
                print("AppKit launch time unavailable")
            return child
        except BaseException:
            child.terminate()
            child.wait(timeout=5)
            raise


def handshake():
    with socket.create_connection(ADDR, timeout=2) as client:
        client.sendall(b"\x05\x01\x00")
        if client.recv(2, socket.MSG_WAITALL) != b"\x05\x00":
            raise RuntimeError("Invalid handshake")


def bench_engine(observer):
    with socket.socket() as check:
        check.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        check.bind(ADDR)
    starts = []
    for i in range(20):
        started = time.monotonic()
        engine = sp.Popen([APP / "Contents/MacOS/ciadpi", "-i", "socks5://127.0.0.1",
                           "-i", "http://127.0.0.1", "-p", str(ADDR[1]), "--split", "1+s",
                           "--tlsrec", "1+s"], env=dict(os.environ, KIYI_PARENT_PID=str(os.getpid())))
        try:
            while True:
                try:
                    handshake()
                    break
                except ConnectionRefusedError:
                    if engine.poll() is not None or time.monotonic() - started > 3:
                        raise
                    time.sleep(.005)
            starts.append(1000 * (time.monotonic() - started))
            if i == 19:
                median, p95, maximum = latency_summary(starts)
                print(f"20 engine starts: median {median:.1f} ms to first SOCKS5 handshake")
                print(f"Engine startup: p95 {p95:.1f} ms, max {maximum:.1f} ms")
                timings = []
                start = time.monotonic()
                for _ in range(500):
                    before = time.monotonic_ns()
                    handshake()
                    timings.append((time.monotonic_ns() - before) / 1_000_000)
                print(f"500 local handshakes in {time.monotonic() - start:.3f}s")
                median, p95, maximum = latency_summary(timings)
                print(f"Handshake: median {median:.3f} ms, p95 {p95:.3f} ms, max {maximum:.3f} ms")
                time.sleep(3)
                sample(observer, engine, 15)
        finally:
            engine.kill()
            engine.wait(timeout=3)


def bench_ui(observer):
    # Use an isolated, ad hoc signed copy and a disposable preferences domain.
    with tempfile.TemporaryDirectory() as tmp:
        bundle = Path(tmp) / "Kiyi.app"
        domain = "local.kiyi.bench." + uuid.uuid4().hex
        command("ditto", APP, bundle)
        command("plutil", "-replace", "CFBundleIdentifier", "-string", domain, bundle / "Contents/Info.plist")
        command("codesign", "-fs", "-", bundle)
        command("defaults", "write", domain, "connectOnLaunch", "-bool", "false")
        try:
            if command("defaults", "read", domain, "connectOnLaunch") != "0":
                raise RuntimeError("Could not disable the proxy in the isolated copy")
            child = start_menu(observer, bundle)
            try:
                time.sleep(5)
                if sp.run(["pgrep", "-P", str(child.pid), "-x", "ciadpi"], stdout=sp.DEVNULL).returncode == 0:
                    raise RuntimeError("Unexpected engine during idle UI sample")
                print("Isolated menu app, proxy off, 5s warm-up")
                sample(observer, child, 60)
            finally:
                child.terminate()
                child.wait(timeout=5)
        finally:
            command("defaults", "delete", domain)


def build_observer(directory):
    observer = Path(directory) / "observer"
    sp.run(["xcrun", "clang", "-fobjc-arc", "-framework", "AppKit", "-x",
            "objective-c", "-", "-o", observer], input=OBSERVER, text=True, check=True)
    return observer


if __name__ == "__main__":
    if (APP / "Contents/Frameworks/Sparkle.framework").exists():
        raise SystemExit("Use the offline build")
    info = plistlib.loads((APP / "Contents/Info.plist").read_bytes())
    print(f"macOS {platform.mac_ver()[0]} {platform.machine()} | "
          f"Kiyi {info['CFBundleShortVersionString']} ({info['CFBundleVersion']})")
    with tempfile.TemporaryDirectory() as tmp:
        observer = build_observer(tmp)
        bench_engine(observer)
        bench_ui(observer)
