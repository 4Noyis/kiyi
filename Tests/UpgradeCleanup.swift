import AppKit

let identifier = CommandLine.arguments[1]
let location = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
guard identifier.hasPrefix("local.kiyi.upgradetest."), location.path.contains("/.kiyi-build.") else {
    exit(1)
}
for step in 0..<50 {
    let hosts = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
    if hosts.isEmpty {
        UserDefaults.standard.removePersistentDomain(forName: identifier)
        exit(0)
    }
    for host in hosts where host.bundleURL?.standardizedFileURL.path == location.path && step == 15 {
        host.terminate()
    }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
}
exit(1)
