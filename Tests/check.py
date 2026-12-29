"""Offline engine integration tests. Targets and listeners stay on loopback."""
import argparse
import hashlib
import os
import shutil
import socket
import subprocess
import sys
import time
from contextlib import closing, contextmanager, nullcontext
from pathlib import Path
from tempfile import TemporaryDirectory

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("engine")
parser.add_argument("--soak-seconds", type=int, default=0,
                    help="Total active test time split equally across profiles (0 runs a short smoke test)")
parser.add_argument("--soak-port", type=int, choices=(18751, 18754),
                    help="Use a separate loopback listener for a concurrent endurance run")
parser.add_argument("--measure-load", action="store_true",
                    help="Measure local bidirectional traffic for 15 seconds per profile")


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def receive(stream, count):
    data = b""
    while len(data) < count:
        part = stream.recv(count - len(data))
        require(part, "Unexpected end of stream")
        data += part
    return data


def handshake():
    with socket.create_connection(ADDRESS, timeout=3) as stream:
        stream.sendall(b"\x05\x01\x00")
        require(receive(stream, 2) == b"\x05\x00", "SOCKS5 handshake failed")


def wait_ready(process):
    for _ in range(100):
        require(process.poll() is None, "Engine exited before becoming ready")
        try:
            handshake()
            return
        except ConnectionRefusedError:
            time.sleep(0.03)
    raise TimeoutError("SOCKS5 listener never became ready")


@contextmanager
def tunnel(mode):
    with socket.socket() as target:
        target.bind(("127.0.0.1", 0))
        target.listen(1)
        target.settimeout(3)
        port = target.getsockname()[1]
        with socket.create_connection(ADDRESS, timeout=3) as client:
            if mode == "HTTP":
                host = f"127.0.0.1:{port}"
                client.sendall(f"CONNECT {host} HTTP/1.1\r\nHost: {host}\r\n\r\n".encode())
                headers = b""
                while b"\r\n\r\n" not in headers:
                    headers += receive(client, 1)
                    require(len(headers) <= 4096, "Unexpected HTTP headers")
                require(headers.startswith(b"HTTP/1.1 200"), "HTTP CONNECT failed")
            else:
                client.sendall(b"\x05\x01\x00")
                require(receive(client, 2) == b"\x05\x00", "SOCKS5 greeting failed")
                client.sendall(b"\x05\x01\x00\x01" + socket.inet_aton("127.0.0.1") + port.to_bytes(2, "big"))
                reply = receive(client, 4)
                require(reply[:3] == b"\x05\x00\x00", "SOCKS5 CONNECT failed")
                receive(client, {1: 6, 4: 18}[reply[3]])
            with closing(target.accept()[0]) as upstream:
                upstream.settimeout(3)
                yield client, upstream


def exchange(pair, tag):
    client, upstream = pair
    payload = tag.encode("ascii") + bytes(range(256))
    client.sendall(payload)
    require(receive(upstream, len(payload)) == payload, "Upstream data mismatch")
    upstream.sendall(payload[::-1])
    require(receive(client, len(payload)) == payload[::-1], "Downstream data mismatch")


def soak(seconds):
    with tunnel("SOCKS5") as socks, tunnel("HTTP") as http:
        started = time.monotonic()
        deadline = started + seconds
        rounds = 0
        while True:
            for mode, persistent in (("SOCKS5", socks), ("HTTP", http)):
                exchange(persistent, f"{mode} before {rounds}")
                with tunnel(mode) as short:
                    exchange(short, f"{mode} short {rounds}")
                exchange(persistent, f"{mode} after {rounds}")
            rounds += 1
            if seconds >= 60 and rounds % 60 == 0:
                print(f"Completed {rounds} rounds in {time.monotonic() - started:.0f}s", flush=True)
            remaining = deadline - time.monotonic()
            if rounds >= 3 and remaining <= 0:
                break
            if remaining > 0:
                time.sleep(min(5 if seconds >= 60 else 0.25, remaining))
        print(f"OK: {rounds} churn rounds with two persistent tunnels", flush=True)


def measure_load(child):
    from concurrent.futures import ThreadPoolExecutor
    from Bench import build_observer, sample

    # Pace two independent tunnels. Count only bytes verified at the other end.
    payload = bytes(range(256)) * 64
    total = 0
    with TemporaryDirectory() as tmp, ThreadPoolExecutor(max_workers=1) as pool:
        observer = build_observer(tmp)
        with tunnel("SOCKS5") as socks, tunnel("HTTP") as http:
            result = pool.submit(sample, observer, child, 15, "loopback load")
            while not result.done():
                for client, upstream in (socks, http):
                    for sender, receiver in ((client, upstream), (upstream, client)):
                        sender.sendall(payload)
                        require(receive(receiver, len(payload)) == payload, "Traffic mismatch")
                        total += len(payload)
                time.sleep(0.01)
            result.result()
    require(total > 0, "No traffic measured")
    print(f"Verified {total / 2**20:.1f} MiB of bidirectional traffic")


def test_profile(args):
    with socket.socket() as check:
        check.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        check.bind(ADDRESS)
    env = dict(os.environ, KIYI_PARENT_PID=str(os.getpid()))
    # Synthetic payloads trigger one engine diagnostic per new tunnel.
    child = subprocess.Popen(args, env=env, stderr=subprocess.DEVNULL)
    try:
        wait_ready(child)
        if options.measure_load:
            print("Power" if "--disorder" in args else "Light", flush=True)
            measure_load(child)
        else:
            soak(options.soak_seconds / 2)
        other = subprocess.run(args, timeout=3, stderr=subprocess.PIPE)
        require(other.returncode != 0, "Port conflict accepted")
        handshake()
    finally:
        if child.poll() is None:
            child.kill()
        child.wait(timeout=5)
    with socket.socket() as check:
        require(check.connect_ex(ADDRESS) != 0, "Listener still running")
    print("OK: SOCKS5, HTTP CONNECT, bidirectional data, port conflict, stop", args[7:])


def test_orphan(args):
    # Model an abrupt GUI exit, with no access to any real user session.
    helper = """
import os, subprocess, sys
proc = subprocess.Popen(sys.argv[1:], env=dict(os.environ, KIYI_PARENT_PID=str(os.getpid())))
print(proc.pid, flush=True)
sys.stdin.readline()
os._exit(0)
"""
    parent = subprocess.Popen([sys.executable, "-c", helper, *args],
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    try:
        pid = int(parent.stdout.readline())
        wait_ready(parent)
    finally:
        parent.stdin.close()
        parent.wait(timeout=5)
        parent.stdout.close()
    for _ in range(100):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            with socket.socket() as check:
                require(check.connect_ex(ADDRESS) != 0, "Orphaned listener")
            print("OK: engine exited after parent loss")
            return
        time.sleep(0.05)
    raise TimeoutError("Engine did not exit after loss of parent")


def run_profiles(engine, lines, port, seconds):
    profiles = [[engine] + line.split() for line in lines if line.strip()]
    require(len(profiles) == 2, "Expected two explicit profiles")
    if seconds:
        require(["--disorder" in args for args in profiles] == [False, True],
                "Expected Light followed by Power")
    # A rebuild can replace Kiyi.app while Light runs. Pin every launch,
    # including the port conflict and orphan checks, to the same private copy.
    with TemporaryDirectory(prefix="kiyi-soak-") if seconds else nullcontext() as tmp:
        if seconds:
            require(os.access(engine, os.X_OK), "Engine must be executable")
            snapshot = Path(tmp) / "ciadpi"
            shutil.copyfile(engine, snapshot)
            snapshot.chmod(0o500)
            digest = hashlib.sha256(snapshot.read_bytes()).hexdigest()
        for args in profiles:
            require(args[1:7] == ["-i", "socks5://127.0.0.1", "-i", "http://127.0.0.1",
                                  "-p", "18748"], "Unexpected listener")
            args[6] = str(port)
            if seconds:
                args[0] = str(snapshot)
                name = "Power" if "--disorder" in args else "Light"
                print(f"Starting {name} on loopback port {port} for {seconds / 2:g}s "
                      f"SHA-256={digest}", flush=True)
            test_profile(args)
            if seconds:
                require(hashlib.sha256(snapshot.read_bytes()).hexdigest() == digest,
                        "Engine snapshot changed during soak")
        test_orphan(profiles[0])


if __name__ == "__main__":
    options = parser.parse_args()
    if options.measure_load and options.soak_seconds:
        parser.error("Choose one of --measure-load and --soak-seconds")
    if not 0 <= options.soak_seconds <= 72 * 3600:
        parser.error("--soak-seconds must be between 0 and 259200")
    if options.soak_port and not options.soak_seconds:
        parser.error("--soak-port requires --soak-seconds")
    # A timed run must not reserve the port used by ordinary development builds.
    ADDRESS = ("127.0.0.1", (options.soak_port or 18751) if options.soak_seconds else (18753 if options.measure_load else 18748))
    run_profiles(os.path.abspath(options.engine), sys.stdin, ADDRESS[1], options.soak_seconds)
