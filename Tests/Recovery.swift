import AppKit

@MainActor
private final class TestNetwork: ConnectivitySource {
    var receive: (@MainActor (ConnectivityEvent) -> Void)?
    func start(_ handler: @escaping @MainActor (ConnectivityEvent) -> Void) { receive = handler }
    func stop() { receive = nil }
    func send(_ event: ConnectivityEvent) { receive?(event) }
}

@MainActor
enum RecoveryTests {
    static func run() async throws {
        let center = NotificationCenter()
        let monitor = ConnectivityMonitor(center: center)
        var wakes = 0
        monitor.start { if $0 == .wake { wakes += 1 } }
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        monitor.stop()
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        precondition(wakes == 1)

        let id = "kiyi.recovery." + UUID().uuidString
        let defaults = UserDefaults(suiteName: id)!
        defaults.set(false, forKey: "connectOnLaunch")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: id)
            try? fm.removeItem(at: dir)
        }
        func file(_ name: String) -> URL { dir.appendingPathComponent(name) }
        func count(_ name: String) -> Int {
            (try? String(contentsOf: file(name), encoding: .utf8).split(separator: "\n").count) ?? 0
        }
        func script(_ name: String, _ body: String) throws -> URL {
            let url = file(name)
            try ("#!/bin/sh\ncd \"$(dirname \"$0\")\" || exit 2\n" + body)
                .write(to: url, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
            return url
        }
        let motor = try script("engine", """
        if test /dev/fd/1 -ef /dev/null && test /dev/fd/2 -ef /dev/null; then
            echo quiet >> quiet
        fi
        echo start >> starts
        i=0
        while test $i -lt 400; do
            i=$((i+1))
            if test -e crashOnce; then /bin/rm -f crashOnce; exit 1; fi
            if test -e crash; then exit 1; fi
            /bin/sleep 0.05
        done
        """)
        let probe = try script("probe", """
        # Wait for the fixture to register its first launch, even on a cold runner.
        i=0
        while ! test -s starts; do
            i=$((i+1))
            if test "$i" -gt 100; then exit 2; fi
            /bin/sleep 0.02
        done
        echo probe >> calls
        case "$*" in
          *gateway.discord.gg*) stage=gateway;;
          *) stage=api;;
        esac
        if test -f "hold-$stage"; then
            echo $$ > "pid-$stage"
            /bin/mv "hold-$stage" "started-$stage"
            exec /bin/sleep 12
        fi
        if test -e offline; then printf '000 0'; exit; fi
        case "$*" in
          *gateway.discord.gg*) printf '101 0.05';;
          *) printf '200 0.04';;
        esac
        """)
        let extra = try script("extra", """
        echo "$*" >> manual
        if test -e delayed; then exec /bin/sleep 3; fi
        case "$*" in
          *www.apple.com*) printf '200';;
          *gateway.discord.gg*) exit 0;;
          *discord.com*) echo 'ip_address: 192.0.2.1';;
          *) exit 3;;
        esac
        """)
        let diagnostics = ManualDiagnostics(curl: extra, resolver: extra, timeout: .milliseconds(600))
        let network = TestNetwork()
        let fast = RecoveryPolicy(settle: .milliseconds(50), retry: [.milliseconds(80), .milliseconds(100)],
                                  restart: [.milliseconds(100), .milliseconds(100), .milliseconds(100)],
                                  startup: .milliseconds(30))
        let session = Session(autoOpen: false, defaults: defaults, connectivity: network, policy: fast,
                              diagnostics: diagnostics, executable: motor, curl: probe)
        defer { session.stop() }
        func wait(_ description: String, until predicate: () -> Bool) async throws {
            for _ in 0..<250 {
                if predicate() { return }
                try await Task.sleep(for: .milliseconds(20))
            }
            fatalError("Timeout waiting for " + description)
        }
        session.start()
        try await wait("first connection") { session.canRelay }
        precondition(count("quiet") == 1, "Engine output must not enter session logs")
        let initial = count("calls")
        precondition(initial == 2 && count("starts") == 1, "Unexpected initial probe or engine count")
        network.send(.sleep)
        network.send(.unavailable)
        network.send(.wake)
        precondition(session.issue == .offline)
        session.test(manual: true)
        precondition(!session.diagnosing && count("manual") == 0)
        try await Task.sleep(for: .milliseconds(120))
        precondition(session.phase == .limited && count("calls") == initial)
        for _ in 0..<15 { network.send(.available) }
        try await wait("network return") { session.canRelay }
        precondition(count("calls") == initial + 2 && count("starts") == 1)
        print("OK: wake, offline pause and coalesced network changes")

        guard let token = await session.beginHandoff() else { fatalError("No handoff") }
        network.send(.unavailable)
        network.send(.available)
        session.test()
        precondition(session.canRelay && count("calls") == initial + 2)
        session.endHandoff(token)
        try await wait("deferred check") { session.canRelay }
        precondition(count("calls") == initial + 4)

        // Hold each probe past the test deadline. A new path must not wait for
        // the old curl timeout or publish a result from the previous connection.
        for stage in ["api", "gateway"] {
            let previous = count("calls")
            try Data().write(to: file("hold-" + stage))
            session.test()
            try await wait("blocked " + stage) { fm.fileExists(atPath: file("started-" + stage).path) }
            network.send(.available)
            network.send(.available)
            precondition(session.results.isEmpty && !session.canRelay)
            try await wait("fresh pair without waiting for old " + stage) { session.canRelay }
            let pidText = try String(contentsOf: file("pid-" + stage), encoding: .utf8)
            let pid = pid_t(pidText.trimmingCharacters(in: .whitespacesAndNewlines))!
            try await wait("old probe exit") { kill(pid, 0) == -1 && errno == ESRCH }
            let interrupted = stage == "api" ? 1 : 2
            precondition(count("calls") == previous + interrupted + 2)
            precondition(count("starts") == 1 && session.activeProfile == .light)
        }
        print("OK: a path change replaces a stalled API or Gateway probe with one fresh pair")
        let before = count("calls")
        try Data().write(to: file("offline"))
        network.send(.available)
        try await wait("bounded retries") { session.phase == .limited && count("calls") == before + 6 }
        try await Task.sleep(for: .milliseconds(220))
        precondition(count("calls") == before + 6 && count("starts") == 1)
        network.send(.available)
        try await wait("temporary probe failure") { session.phase == .limited }
        try fm.removeItem(at: file("offline"))
        guard let waiting = await session.beginHandoff() else { fatalError("Lost launch during retry") }
        precondition(session.canRelay)
        session.endHandoff(waiting)
        precondition(count("starts") == 1 && session.activeProfile == .light)
        print("OK: handoff protection, bounded retries and recovery on the same engine")

        precondition(count("manual") == 0 && session.manualResult == nil)
        guard let locked = await session.beginHandoff() else { fatalError("No handoff") }
        session.test(manual: true)
        session.test(manual: true)
        precondition(count("manual") == 0)
        session.endHandoff(locked)
        session.test(manual: true)
        try await wait("manual probes") { session.canRelay && !session.diagnosing }
        precondition(count("manual") == 3 && session.issue == nil)
        precondition(session.manualResult == ManualResult(apple: .passed, apiDNS: .passed, gatewayDNS: .failed))
        network.send(.available)
        try await wait("discard stale evidence") { session.canRelay }
        precondition(session.manualResult == nil && count("manual") == 3)
        try Data().write(to: file("delayed"))
        session.test(manual: true)
        try await wait("diagnostic deadline") { session.canRelay && !session.diagnosing }
        precondition(session.manualResult == ManualResult() && count("manual") == 6)
        session.test(manual: true)
        try await wait("three pending checks") { count("manual") == 9 }
        let old = network.receive
        network.send(.wake)
        session.stop()
        precondition(session.manualResult == nil && !session.diagnosing)
        print("OK: manual checks only, coalesced handoff, timeout, path change and cancellation")
        let stopped = count("calls")
        try await Task.sleep(for: .milliseconds(120))
        precondition(session.phase == .stopped && network.receive == nil && count("calls") == stopped)
        session.start()
        try await wait("second connection") { session.canRelay }
        old?(.unavailable)
        precondition(session.canRelay)

        try Data().write(to: file("crashOnce"))
        try await wait("recovered engine") { session.canRelay && count("starts") == 3 }
        precondition(count("starts") == 3)
        try Data().write(to: file("crash"))
        try await wait("crash loop cutoff") { session.phase == .failed }
        precondition(count("starts") == 5 && network.receive == nil)
        try fm.removeItem(at: file("crash"))
        session.start()
        try await wait("manual recovery") { session.canRelay }
        try Data().write(to: file("crash"))
        try await wait("restart delay") { session.phase == .starting }
        session.stop()
        try await Task.sleep(for: .milliseconds(200))
        precondition(count("starts") == 6 && session.phase == .stopped)
        try fm.removeItem(at: file("crash"))
        print("OK: old events ignored, engine recovery, crash budget and Stop during retry")

        // A route change can arrive before the startup timer fires or just
        // before Discord releases the handoff. Neither should probe early.
        let policy = RecoveryPolicy(settle: .milliseconds(300), startup: .milliseconds(30))
        let launches = count("starts")
        let settling = Session(autoOpen: false, defaults: defaults, connectivity: network,
                               policy: policy, executable: motor, curl: probe)
        defer { settling.stop() }
        func verifyQuietPeriod(_ stage: String, handoff: UUID? = nil) async throws {
            let previous = count("calls")
            let changed = ContinuousClock.now
            network.send(.available)
            if let handoff { settling.endHandoff(handoff) }
            try await wait(stage + " API probe") { count("calls") > previous }
            precondition(changed.duration(to: .now) >= policy.settle, stage + " bypassed path settling")
            try await wait(stage + " recovery") { settling.canRelay }
            precondition(count("calls") == previous + 2 && count("starts") == launches + 1)
        }
        settling.start()
        try await verifyQuietPeriod("startup")
        guard let handoff = await settling.beginHandoff() else { fatalError("No handoff") }
        try await verifyQuietPeriod("handoff", handoff: handoff)
        print("OK: startup and handoff respect the latest path change on the same engine")
    }
}
