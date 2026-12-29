import Foundation

/// Opt-in integration test. Only the two public probes used by the app are sent.
@main
struct Live {
    enum Failure: Error { case engineUnavailable }

    static func main() {
        var passed = true
        for profile in [Profile.light, .power] {
            do {
                if try !run(profile) { passed = false }
            } catch {
                print(profile.title, "Local test failed. Check the bundle and port 18750.")
                passed = false
            }
        }
        if !passed { exit(EXIT_FAILURE) }
    }

    static func run(_ profile: Profile) throws -> Bool {
        let engine = Engine(port: 18750, profile: profile)
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "Kiyi.app/Contents/MacOS/ciadpi")
        child.arguments = engine.args
        var environment = ProcessInfo.processInfo.environment
        environment["KIYI_PARENT_PID"] = String(getpid())
        child.environment = environment
        try child.run()
        defer {
            if child.isRunning { kill(child.processIdentifier, SIGKILL) }
            child.waitUntilExit()
        }
        Thread.sleep(forTimeInterval: 0.5)
        var passed = true
        for target in Probe.allCases {
            guard child.isRunning else { throw Failure.engineUnavailable }
            let curl = Process()
            curl.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
            curl.arguments = target.arguments(for: engine)
            let pipe = Pipe()
            curl.standardOutput = pipe
            try curl.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            curl.waitUntilExit()
            guard child.isRunning else { throw Failure.engineUnavailable }
            let result = Measurement(String(decoding: data, as: UTF8.self))
            print(profile.title, target, "HTTP", result.code, result.milliseconds.map { "\($0) ms" } ?? "n/a")
            if result.code != target.expected { passed = false }
        }
        return passed
    }
}
