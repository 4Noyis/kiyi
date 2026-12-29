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

        // Inject a change in the same turn that starts the API probe. The
        // completion handler cannot return to the main actor until we yield.
        session.test()
        network.send(.available)
        network.send(.available)
        try await wait("fresh pair after an in-flight change") { session.canRelay }
        precondition(count("calls") == initial + 8 && count("starts") == 1)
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
        print("OK: old events ignored, engine recovery, crash budget and Stop during retry")
    }
}
