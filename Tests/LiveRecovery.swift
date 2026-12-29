import AppKit
import Combine

/// Keep only event categories and outcomes. A path event alone cannot identify
/// an interface switch, and a wake only counts after an observed sleep.
@MainActor
private final class FieldMonitor: ConnectivitySource {
    private let source: ConnectivityMonitor
    private var armed = false
    private var asleep = false
    private var wakePending = false
    private var pathPending = false
    private(set) var wakes = 0
    private(set) var paths = 0
    var pending: Bool { asleep || wakePending || pathPending }

    init(center: NotificationCenter) { source = ConnectivityMonitor(center: center) }

    func start(_ receive: @escaping @MainActor (ConnectivityEvent) -> Void) {
        source.start { [weak self] event in
            self?.record(event)
            receive(event)
        }
    }

    func stop() { source.stop() }

    // Only count transitions after validating the original listening process.
    func arm() { armed = true }

    func record(_ event: ConnectivityEvent) {
        guard armed else { return }
        switch event {
        case .sleep:
            asleep = true
        case .wake:
            if asleep { wakePending = true }
            asleep = false
        case .unavailable, .available:
            pathPending = true
        }
        print("Event:", event)
    }

    func recovered() {
        guard !asleep else { return }
        if wakePending { wakes += 1 }
        if pathPending { paths += 1 }
        wakePending = false
        pathPending = false
    }

    func report() {
        print("Recovered sleep/wake cycles:", wakes)
        print("Recovered path changes (coalesced):", paths)
        print("Unresolved transition:", pending)
    }
}

/// Opt-in live probes on an isolated port. Never sleep the Mac or relaunch Discord.
@main
struct LiveRecovery {
    enum Failure: Error { case unavailable, unexpectedState, listenerChanged, verifierTimeout }

    // The listener query emits only PIDs. Never block indefinitely on a
    // system utility or copy its error messages to the field log.
    static func checkedPID(_ process: Process, timeout: DispatchTimeInterval = .seconds(3)) throws -> Int32 {
        let pipe = Pipe()
        let done = DispatchSemaphore(value: 0)
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in done.signal() }
        try process.run()
        guard done.wait(timeout: .now() + timeout) == .success else {
            if process.isRunning { process.terminate() }
            throw Failure.verifierTimeout
        }
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0,
              let pid = Int32(String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)),
              pid > 0 else { throw Failure.unavailable }
        return pid
    }

    @MainActor
    static func main() async {
        do { try await run() }
        catch {
            print("Recovery check failed:", error as? Failure ?? .unexpectedState)
            exit(1)
        }
    }

    @MainActor
    static func run() async throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == ["--self-test"] {
            let monitor = FieldMonitor(center: NotificationCenter())
            monitor.record(.sleep)
            monitor.record(.wake)
            monitor.record(.available)
            precondition(!monitor.pending)
            monitor.arm()
            monitor.record(.wake)
            monitor.recovered()
            precondition(monitor.wakes == 0 && monitor.paths == 0)
            monitor.record(.sleep)
            monitor.record(.unavailable)
            monitor.recovered()
            precondition(monitor.pending && monitor.paths == 0)
            monitor.record(.wake)
            monitor.record(.available)
            monitor.record(.available)
            precondition(monitor.pending)
            monitor.recovered()
            monitor.recovered()
            precondition(!monitor.pending && monitor.wakes == 1 && monitor.paths == 1)
            let healthy = Process()
            healthy.executableURL = URL(fileURLWithPath: "/bin/echo")
            healthy.arguments = ["42"]
            guard try checkedPID(healthy) == 42 else { throw Failure.unexpectedState }
            let stalled = Process()
            stalled.executableURL = URL(fileURLWithPath: "/bin/sleep")
            stalled.arguments = ["10"]
            do {
                _ = try checkedPID(stalled, timeout: .milliseconds(100))
                throw Failure.unexpectedState
            } catch Failure.verifierTimeout {}
            print("OK: baseline, unmatched wake, suspended checks, coalesced paths and verifier timeout")
            return
        }
        let duration: Int?
        if arguments.count == 2, arguments[0] == "--observe-seconds",
           let seconds = Int(arguments[1]), (1...86400).contains(seconds) {
            duration = seconds
        } else if arguments.isEmpty || arguments == ["--retest"] {
            duration = nil
        } else {
            print("Usage: recovery [--self-test | --retest | --observe-seconds 1...86400]")
            exit(2)
        }
        setbuf(stdout, nil)
        let id = "kiyi.live." + UUID().uuidString
        let defaults = UserDefaults(suiteName: id)!
        defaults.set(false, forKey: "connectOnLaunch")
        defaults.set("light", forKey: "profile")
        let center = duration == nil ? NotificationCenter() : NSWorkspace.shared.notificationCenter
        let events = FieldMonitor(center: center)
        let port = 18752
        let session = Session(autoOpen: false, defaults: defaults, connectivity: events,
                              port: port, executable: URL(fileURLWithPath: "Kiyi.app/Contents/MacOS/ciadpi"))
        defer {
            session.stop()
            defaults.removePersistentDomain(forName: id)
        }
        func listener() async throws -> Int32 {
            // Allow a full probe pair and both delayed retries.
            for _ in 0..<600 {
                if session.canRelay { break }
                if session.phase == .failed { throw Failure.unavailable }
                try await Task.sleep(for: .milliseconds(100))
            }
            return try verifiedListener()
        }
        func verifiedListener() throws -> Int32 {
            guard session.canRelay else { throw Failure.unavailable }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
            process.arguments = ["-nP", "-a", "-iTCP:\(port)", "-sTCP:LISTEN", "-t"]
            let pid = try checkedPID(process)
            for probe in Probe.allCases {
                guard let result = session.results[probe], result.code == probe.expected else {
                    throw Failure.unexpectedState
                }
                print(probe, "HTTP", result.code)
            }
            return pid
        }
        session.start()
        let before = try await listener()
        guard session.manualResult == nil else { throw Failure.unexpectedState }
        events.arm()
        if let duration {
            print("Observing natural events for", duration, "seconds")
            let deadline = Task { try await Task.sleep(for: .seconds(duration), clock: .continuous) }
            var failure: Failure? {
                didSet { deadline.cancel() }
            }
            let subscription = session.$phase.dropFirst().sink { phase in
                // Published values arrive before the property changes. Inspect
                // the session on the next turn, after any newer event has run.
                if phase == .failed { failure = .unavailable }
                if phase == .limited { print("Checks paused or limited") }
                if phase == .running {
                    Task { @MainActor in
                        guard session.canRelay else { return }
                        do {
                            guard try verifiedListener() == before else {
                                failure = .listenerChanged
                                return
                            }
                            events.recovered()
                            events.report()
                        } catch { failure = .unexpectedState }
                    }
                }
            }
            defer { subscription.cancel() }
            _ = await deadline.result
            events.report()
            if let failure { throw failure }
            guard !events.pending, session.canRelay, session.manualResult == nil,
                  try verifiedListener() == before else { throw Failure.unexpectedState }
            print("Observation ended. Zero counts mean untested.")
            return
        }
        if arguments == ["--retest"] {
            session.test(manual: true)
            guard try await listener() == before else { throw Failure.listenerChanged }
            for _ in 0..<40 where session.diagnosing {
                try await Task.sleep(for: .milliseconds(100))
            }
            guard let extra = session.manualResult, session.issue == nil else { throw Failure.unexpectedState }
            print("Manual check: Apple", extra.apple, "API DNS", extra.apiDNS, "Gateway DNS", extra.gatewayDNS)
        }
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        guard session.phase == .limited, session.results.isEmpty else { throw Failure.unexpectedState }
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        guard session.phase == .checking else { throw Failure.unexpectedState }
        guard try await listener() == before else { throw Failure.listenerChanged }
        guard session.manualResult == nil else { throw Failure.unexpectedState }
        events.recovered()
        guard events.wakes == 1 else { throw Failure.unexpectedState }
        print("OK: live checks after simulated wake, original engine still listening")
    }
}
