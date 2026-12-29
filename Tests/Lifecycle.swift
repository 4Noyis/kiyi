import AppIntents
import Foundation
import ServiceManagement

@MainActor
private final class TestLogin: LoginService {
    var status = SMAppService.Status.notRegistered
    var fails = false
    func setEnabled(_ enabled: Bool) throws {
        if fails { throw CocoaError(.fileWriteNoPermission) }
        status = enabled ? .enabled : .notRegistered
    }
}

private func testUpdaterHandoffs() {
    func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }

    var delayed = LaunchGate(since: at(0), existing: [])
    delayed.suppressRelayLaunch(at: at(5))
    precondition(!delayed.accept(pid: 20, launched: at(6), now: at(6), isLauncher: true))
    // A notification from before the restart must not consume the expected client.
    precondition(!delayed.accept(pid: 21, launched: at(4), now: at(7)))
    precondition(!delayed.accept(pid: 22, launched: at(8), now: at(8), isLauncher: true))
    // The client started inside the window, but its notification arrived outside it.
    precondition(!delayed.accept(pid: 23, launched: at(24), now: at(27)))
    precondition(!delayed.accept(pid: 23, launched: at(24), now: at(28)))
    precondition(delayed.accept(pid: 24, launched: at(28), now: at(28)))

    var abandoned = LaunchGate(since: at(0), existing: [])
    abandoned.suppressRelayLaunch(at: at(0))
    precondition(!abandoned.accept(pid: 30, launched: at(19), now: at(19), isLauncher: true))
    precondition(abandoned.accept(pid: 31, launched: at(20), now: at(20)))
    print("OK: out-of-order events, delayed client delivery and reopening after an abandoned launcher")

    var burst = LaunchGate(since: at(0), existing: [])
    for (pid, time) in [(pid_t(40), at(0)), (41, at(4))] {
        burst.suppressRelayLaunch(at: time)
        precondition(!burst.accept(pid: pid, launched: time, now: time))
    }
    // Cancelling the third open frees exactly one restart, even if cancellation repeats.
    burst.suppressRelayLaunch(at: at(6))
    precondition(!burst.accept(pid: 42, launched: at(7), now: at(7), isLauncher: true))
    burst.cancelRelayLaunch()
    burst.cancelRelayLaunch()
    precondition(burst.accept(pid: 43, launched: at(8), now: at(8)))
    burst.suppressRelayLaunch(at: at(8))
    precondition(!burst.accept(pid: 44, launched: at(9), now: at(9)))

    // Starts at 0, 4 and 8 expire individually. A blocked PID cannot retry on expiry.
    for (pid, expiry) in [(pid_t(45), 20.0), (48, 24.0), (51, 28.0)] {
        let before = at(expiry - 1), boundary = at(expiry)
        precondition(!burst.accept(pid: pid, launched: before, now: before))
        precondition(!burst.accept(pid: pid, launched: before, now: boundary))
        precondition(burst.accept(pid: pid + 1, launched: boundary, now: boundary))
        burst.suppressRelayLaunch(at: boundary)
        precondition(!burst.accept(pid: pid + 2, launched: boundary, now: boundary))
    }
    print("OK: cancellation preserves prior starts and repeated bursts obey the rolling restart limit")
}

@main
struct Lifecycle {
    @MainActor static func main() async throws {
        try await AlertsTests.run()
        DiagnosticTests.run()
        try await RecoveryTests.run()
        let service = TestLogin()
        let login = Startup(service: service)
        precondition(!login.requested)
        login.setEnabled(true)
        precondition(login.requested)
        service.status = .requiresApproval
        login.refresh()
        precondition(login.requested)
        service.fails = true
        login.setEnabled(false)
        precondition(login.failed && login.requested)
        service.fails = false
        login.setEnabled(false)
        precondition(!login.failed && !login.requested)

        let id = "kiyi.test." + UUID().uuidString
        let prefs = UserDefaults(suiteName: id)!
        defer { prefs.removePersistentDomain(forName: id) }
        precondition(DiscordLauncher.bundleIdentifier == "com.hnc.Discord")
        precondition(!DiscordLauncher.trustedProcess(ProcessInfo.processInfo.processIdentifier))
        precondition(!DiscordLauncher.trustedBundle(at: URL(fileURLWithPath: "/usr/bin/true")))
        for path in CommandLine.arguments.dropFirst() {
            precondition(DiscordLauncher.trustedBundle(at: URL(fileURLWithPath: path)))
        }
        print("OK: reject unrelated process and launcher identities")
        prefs.set("standard", forKey: "profile")
        prefs.set(true, forKey: "route.chrome")
        testUpdaterHandoffs()
        let now = Date(timeIntervalSinceReferenceDate: 0)
        var gate = LaunchGate(since: now, existing: [99])
        precondition(!gate.accept(pid: 99, launched: now, now: now))
        precondition(!gate.accept(pid: 2, launched: now.addingTimeInterval(-2), now: now))
        precondition(!gate.accept(pid: 1, launched: now.addingTimeInterval(5), now: now))
        precondition(gate.accept(pid: 3, launched: now, now: now))
        precondition(!gate.accept(pid: 3, launched: now, now: now))
        gate.suppressRelayLaunch(at: now)
        precondition(!gate.accept(pid: 4, launched: now, now: now))
        let quick = now.addingTimeInterval(10)
        precondition(!gate.accept(pid: 4, launched: now, now: quick))
        precondition(gate.accept(pid: 7, launched: quick, now: quick))
        gate.suppressRelayLaunch(at: quick)
        precondition(!gate.accept(pid: 8, launched: quick, now: quick, isLauncher: true))
        precondition(!gate.accept(pid: 9, launched: quick, now: quick))
        precondition(gate.accept(pid: 10, launched: quick, now: quick))
        gate.suppressRelayLaunch(at: quick)
        precondition(!gate.accept(pid: 11, launched: quick, now: quick))
        precondition(!gate.accept(pid: 12, launched: quick, now: quick))
        var failedOpen = LaunchGate(since: now, existing: [])
        for _ in 0..<3 {
            failedOpen.suppressRelayLaunch(at: now)
            failedOpen.cancelRelayLaunch()
        }
        precondition(failedOpen.accept(pid: 13, launched: quick, now: quick))
        print("OK: quick reopen, launcher handoff, failed open and restart burst limit")
        let later = now.addingTimeInterval(31)
        precondition(!gate.accept(pid: 5, launched: now, now: later))
        precondition(gate.accept(pid: 6, launched: later, now: later))
        print("OK: pre-existing, duplicate, stale and recursive launch guards")
        let cancelled = Session(autoOpen: false, defaults: prefs, executable: nil)
        cancelled.stop()
        let initial = Session(autoOpen: false, defaults: prefs, executable: nil)
        try await Task.sleep(nanoseconds: 100_000_000)
        precondition(initial.phase == .failed)
        precondition(cancelled.phase == .stopped)
        prefs.set(false, forKey: "connectOnLaunch")
        let idle = Session(autoOpen: false, defaults: prefs, executable: nil)
        await Task.yield()
        precondition(idle.phase == .stopped)
        ProxyActions.session = idle
        let statusResult = try await ProxyStatusIntent().perform()
        precondition(statusResult.value == Phase.stopped.label && idle.phase == .stopped)
        let startResult = try await StartProxyIntent().perform()
        precondition(startResult.value == Phase.failed.label && idle.phase == .failed)
        let stopResult = try await StopProxyIntent().perform()
        precondition(stopResult.value == Phase.stopped.label && idle.phase == .stopped)
        ProxyActions.session = nil
        print("OK: all three Shortcuts actions share the current proxy session")
        precondition(idle.profile == .power)
        idle.profile = .power
        precondition(prefs.string(forKey: "profile") == "power")
        prefs.set(true, forKey: "connectOnLaunch")
        let startup = Session(autoOpen: false, defaults: prefs, executable: nil)
        try await Task.sleep(nanoseconds: 100_000_000)
        precondition(startup.phase == .failed && startup.profile == .power)
        startup.stop()
        precondition(startup.phase == .stopped)
        print("OK: login, permission denial, preference restoration and auto-connect")

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func script(_ name: String, _ body: String) throws -> URL {
            let url = folder.appendingPathComponent(name)
            try ("#!/bin/sh\n" + body).write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
            return url
        }
        let motor = try script("engine", """
        test "$KIYI_PARENT_PID" = "$PPID" || exit 99
        echo "$*" >> "$(dirname "$0")/launches"
        exec /bin/sleep 30
        """)
        let curl = try script("probe", """
        base=$(dirname "$0")
        echo check >> "$base/probes"
        if [ -e "$base/offline" ] || [ "$(wc -l < "$base/launches")" -lt 2 ]; then
          printf '000 0'
        else
          case "$*" in
            *gateway.discord.gg*) printf '101 0.25';;
            *) printf '200 0.5';;
          esac
        fi
        """)
        prefs.set(false, forKey: "connectOnLaunch")
        prefs.set("automatic", forKey: "profile")
        let session = Session(autoOpen: false, defaults: prefs, executable: motor, curl: curl)
        defer { session.stop() }
        func settle() async throws {
            for _ in 0..<150 {
                if !session.phase.busy { return }
                try await Task.sleep(nanoseconds: 50_000_000)
            }
            fatalError("Timed out waiting for a stable phase")
        }
        session.start()
        try await settle()
        precondition(session.phase == .running && session.activeProfile == .power)
        precondition(session.results[.gateway]?.milliseconds == 250)
        session.stop()
        prefs.set("standard", forKey: "lastWorking")
        session.start()
        precondition(session.activeProfile == .power)
        try await settle()
        func probeCount() throws -> Int {
            try String(contentsOf: folder.appendingPathComponent("probes"), encoding: .utf8)
                .split(separator: "\n").count
        }
        // Launching during a manual check must wait for both probes.
        session.test()
        precondition(session.phase == .checking)
        guard let first = await session.beginHandoff() else { fatalError("Missed fresh launch") }
        let before = try probeCount()
        session.test()
        session.test()
        precondition(session.canRelay && session.phase == .running)
        session.endHandoff(first)
        precondition(session.phase == .checking)
        try await settle()
        let after = try probeCount()
        precondition(session.canRelay && after == before + 2)
        print("OK: launch waits for retest and repeated retests defer until handoff finishes")
        try Data().write(to: folder.appendingPathComponent("offline"))
        session.test()
        try await settle()
        precondition(session.phase == .limited)
        let denied = await session.beginHandoff()
        precondition(denied == nil)
        try FileManager.default.removeItem(at: folder.appendingPathComponent("offline"))
        session.test()
        try await settle()
        precondition(session.canRelay && session.activeProfile == .power)
        print("OK: simulated network recovery through retest without an engine restart")
        try Data().write(to: folder.appendingPathComponent("offline"))
        session.stop()
        session.profile = .light
        session.start()
        try await settle()
        precondition(session.phase == .limited && session.activeProfile == .light)
        session.stop()
        session.profile = .automatic
        session.start()
        try await settle()
        precondition(session.phase == .limited && session.activeProfile == .light)
        let launches = try String(contentsOf: folder.appendingPathComponent("launches"), encoding: .utf8)
        precondition(launches.split(separator: "\n").count == 6)
        print("OK: fallback, cached profile, manual mode, offline limit and non-disruptive retest")
        session.stop()

        try FileManager.default.removeItem(at: folder.appendingPathComponent("offline"))
        session.start()
        guard let stale = await session.beginHandoff() else { fatalError("No handoff") }
        session.test()
        let waiting = Task { await session.beginHandoff() }
        await Task.yield()
        waiting.cancel()
        let cancelledToken = await waiting.value
        precondition(cancelledToken == nil)
        session.stop()
        session.start()
        guard let current = await session.beginHandoff() else { fatalError("Restart blocked") }
        session.test()
        session.endHandoff(stale)
        precondition(session.phase == .running)
        session.endHandoff(current)
        precondition(session.phase == .checking)
        try await settle()
        precondition(session.phase == .running)
        session.stop()
        print("OK: offline, cancellation and stale handoff guards")

        // The healthy fixture above would incorrectly grant a restart budget
        // to an engine that never listened but survived the startup delay.
        let disconnected = try script("disconnected", "printf '000 0'; exit 7")
        // Hold the second engine until startup probes finish, even on a busy runner.
        let delayed = """
        i=0
        while [ ! -f release ] && [ "$i" -lt 300 ]; do
            i=$((i+1))
            /bin/sleep 0.05
        done
        """
        for (name, gate) in [("immediate", ""), ("delayed", delayed)] {
            let failing = try script("failing-" + name, """
            cd "$(dirname "$0")" || exit 2
            echo start >> "\(name)-starts"
            \(gate)
            exit 1
            """)
            let crashed = Session(autoOpen: false, defaults: prefs, executable: failing, curl: disconnected)
            defer { crashed.stop() }
            crashed.profile = .light
            func waitForPhase(_ expected: Phase) async throws {
                let deadline = ContinuousClock.now.advanced(by: .seconds(10))
                while crashed.phase != expected && ContinuousClock.now < deadline {
                    try await Task.sleep(for: .milliseconds(50))
                }
                precondition(crashed.phase == expected && !crashed.canRelay,
                             "\(name) exit expected \(expected), got \(crashed.phase)")
            }
            crashed.start()
            if name == "delayed" {
                try await waitForPhase(.limited)
                try Data().write(to: folder.appendingPathComponent("release"))
            }
            try await waitForPhase(.failed)
            let starts = try String(contentsOf: folder.appendingPathComponent(name + "-starts"), encoding: .utf8)
            precondition(starts == "start\n", "Unexpected restart after \(name) exit")
        }

        let slow = try script("slow-probe", "exec /bin/sleep 5")
        let busy = Session(autoOpen: false, defaults: prefs, executable: motor, curl: slow)
        defer { busy.stop() }
        busy.start()
        for _ in 0..<60 {
            if busy.phase == .checking { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        precondition(busy.phase == .checking)
        busy.stop()
        busy.start()
        busy.stop()
        try await Task.sleep(nanoseconds: 700_000_000)
        precondition(busy.phase == .stopped && busy.results.isEmpty && !busy.canRelay)
        print("OK: engine crash, cancelled startup and late probe callbacks")
    }
}
