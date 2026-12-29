import AppKit

/// Opt-in live probes on an isolated port. Never sleep the Mac or relaunch Discord.
@main
struct LiveRecovery {
    enum Failure: Error { case unavailable, unexpectedState, listenerChanged }

    @MainActor
    static func main() async throws {
        let id = "kiyi.live." + UUID().uuidString
        let defaults = UserDefaults(suiteName: id)!
        defaults.set(false, forKey: "connectOnLaunch")
        defaults.set("light", forKey: "profile")
        let center = NotificationCenter()
        let port = 18752
        let session = Session(autoOpen: false, defaults: defaults, connectivity: ConnectivityMonitor(center: center),
                              port: port, executable: URL(fileURLWithPath: "Kiyi.app/Contents/MacOS/ciadpi"))
        defer {
            session.stop()
            defaults.removePersistentDomain(forName: id)
        }
        func listener() async throws -> Data {
            for _ in 0..<200 {
                if session.canRelay { break }
                if session.phase == .failed { throw Failure.unavailable }
                try await Task.sleep(for: .milliseconds(100))
            }
            guard session.canRelay else { throw Failure.unavailable }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
            process.arguments = ["-nP", "-a", "-iTCP:\(port)", "-sTCP:LISTEN", "-t"]
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            let pid = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0, !pid.isEmpty else { throw Failure.unavailable }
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
        if CommandLine.arguments.contains("--retest") {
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
        print("OK: live checks after simulated wake, original engine still listening")
    }
}
