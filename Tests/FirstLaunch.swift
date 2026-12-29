import AppKit

// Only run on a disposable desktop with no installed copy or saved preferences.
let id = "local.kiyi.desktop"
let path = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
let build = CommandLine.arguments[2]
guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true",
      path.lastPathComponent == "Kiyi.app",
      NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty,
      Bundle(url: path)?.object(forInfoDictionaryKey: "CFBundleVersion") as? String == build
else { fatalError("Unexpected host or installed application") }

let options = NSWorkspace.OpenConfiguration()
options.activates = false
options.createsNewApplicationInstance = true
NSWorkspace.shared.openApplication(at: path, configuration: options) { application, error in
    guard let app = application, app.bundleIdentifier == id,
          app.bundleURL?.resolvingSymlinksInPath().path == path.resolvingSymlinksInPath().path
    else {
        print("Launch failed", error?.localizedDescription ?? "Wrong identity")
        exit(1)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
        guard app.isFinishedLaunching, !app.isTerminated else { exit(1) }
        print("OK: launched signed Kıyı build \(build)")
        guard app.terminate() else { exit(1) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            exit(app.isTerminated ? 0 : 1)
        }
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 35) { exit(1) }
RunLoop.main.run()
