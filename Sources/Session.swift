import AppKit
import SwiftUI

enum Phase: Equatable {
    case stopped, starting, checking, running, limited, failed

    var label: String {
        switch self {
        case .stopped: return String(localized: "Proxy off")
        case .starting: return String(localized: "Starting…")
        case .checking: return String(localized: "Checking…")
        case .running: return String(localized: "Proxy on")
        case .limited: return String(localized: "Check failed")
        case .failed: return String(localized: "Unavailable")
        }
    }

    var busy: Bool { self == .starting || self == .checking }
    var started: Bool { self != .stopped && self != .failed }
}

@MainActor
final class Session: ObservableObject {
    @Published var profile: Profile {
        didSet { defaults.set(profile.rawValue, forKey: "profile") }
    }
    private let defaults: UserDefaults
    private let executable: URL?
    private let curl: URL
    @Published var phase = Phase.stopped
    @Published private(set) var connecting = false
    @Published var results: [Probe: Measurement] = [:]
    @Published private(set) var activeProfile: Profile = .light
    private var fallback: Profile?
    @Published var notice: LocalizedStringKey?

    private let relay: DiscordRelay?
    private let connectivity: ConnectivitySource?
    private let policy: RecoveryPolicy
    private let alerts: ConnectionAlerts?
    private let diagnostics: ManualDiagnostics
    private var manualPending = false
    @Published private(set) var manualResult: ManualResult?
    @Published private(set) var diagnosing = false

    var issue: ConnectionIssue? {
        guard phase == .limited, !sleeping else { return nil }
        if !online { return .offline }
        if diagnosing { return nil }
        return ConnectionIssue.diagnose(online: online, results: results, manual: manualResult)
    }

    private func clearDiagnostics() {
        diagnostics.cancel()
        manualResult = nil
        diagnosing = false
        manualPending = false
    }
    private var sleeping = false
    private var online = true
    private var settleUntil: ContinuousClock.Instant?
    private var checkTask: Task<Void, Never>?
    private var retries = 0
    private var previouslyHealthy = false
    private var crashes: [ContinuousClock.Instant] = []
    private var reachable: Bool { online && !sleeping }
    var canRetest: Bool { phase.started && !phase.busy && !diagnosing }
    var canRelay: Bool { child?.isRunning == true && !connecting && phase == .running }
    private var startupTask: Task<Void, Never>?
    private var retiring: Process?
    private var child: Process?
    private var probe: Process?
    private var generation = UUID()
    private var handoff: UUID?
    private var retestPending = false
    private var autoOpen: Bool
    private var pendingDesktopLaunch = false
    private let port: Int
    var engine: Engine { Engine(port: port, profile: activeProfile) }

    init(autoOpen: Bool = CommandLine.arguments.contains("--desktop"),
         defaults: UserDefaults = .standard,
         relay: DiscordRelay? = nil,
         connectivity: ConnectivitySource? = nil,
         policy: RecoveryPolicy = RecoveryPolicy(),
         diagnostics: ManualDiagnostics? = nil,
         alerts: ConnectionAlerts? = nil,
         port: Int = 18743,
         executable: URL? = Bundle.main.url(forAuxiliaryExecutable: "ciadpi"),
         curl: URL = URL(fileURLWithPath: "/usr/bin/curl")) {
        self.defaults = defaults
        self.relay = relay
        self.connectivity = connectivity
        self.policy = policy
        self.alerts = alerts
        self.diagnostics = diagnostics ?? ManualDiagnostics()
        self.port = port
        self.executable = executable
        self.curl = curl
        self.profile = Profile(saved: defaults.string(forKey: "profile")) ?? .automatic
        self.autoOpen = autoOpen
        if autoOpen || (defaults.object(forKey: "connectOnLaunch") as? Bool ?? true) {
            startupTask = Task { [weak self] in
                guard !Task.isCancelled else { return }
                self?.start()
            }
        }
    }

    func stop(error: LocalizedStringKey? = nil) {
        alerts?.receive(error == nil || sleeping ? .reset : .problem)
        generation = UUID()
        connectivity?.stop()
        checkTask?.cancel()
        checkTask = nil
        sleeping = false
        online = true
        settleUntil = nil
        previouslyHealthy = false
        crashes.removeAll()
        retries = 0
        handoff = nil
        retestPending = false
        autoOpen = false
        startupTask?.cancel()
        startupTask = nil
        relay?.end()
        resetEngine(error: error)
    }

    private func resetEngine(error: LocalizedStringKey? = nil) {
        pendingDesktopLaunch = false
        clearDiagnostics()
        let old = child
        child = nil
        cancelProbe()
        if let old, old.isRunning {
            kill(old.processIdentifier, SIGKILL)
            retiring = old
        }
        results.removeAll()
        connecting = false
        phase = error == nil ? .stopped : .failed
        notice = error
    }

    func start() {
        guard child == nil, !phase.started else { return }
        alerts?.receive(.pause)
        relay?.begin(self)
        let current = generation
        connectivity?.start { [weak self] event in
            guard let self, self.generation == current else { return }
            self.handle(event)
        }
        pendingDesktopLaunch = autoOpen
        autoOpen = false
        let last = Profile(saved: defaults.string(forKey: "lastWorking"))
        activeProfile = profile == .automatic ? (last == .power ? .power : .light) : profile
        fallback = profile == .automatic ? (activeProfile == .light ? .power : .light) : nil
        launch()
    }

    private func launch() {
        // A previous instance may still own the listener. Never wait for it on the UI thread.
        if let previous = retiring, previous.isRunning {
            connecting = true
            phase = .starting
            startupTask = Task { [weak self] in
                for _ in 0..<100 {
                    guard !Task.isCancelled, previous.isRunning else { break }
                    try? await Task.sleep(nanoseconds: 20_000_000)
                }
                guard !Task.isCancelled, let self, self.retiring === previous else { return }
                guard !previous.isRunning else {
                    self.stop(error: "Unable to start the proxy.")
                    return
                }
                self.launch()
            }
            return
        }
        retiring = nil
        let process = Process()
        guard let url = executable else {
            stop(error: "The bundled proxy engine is missing.")
            return
        }
        process.executableURL = url
        process.arguments = engine.args
        // Native errors can contain destination names or addresses.
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.environment = ProcessInfo.processInfo.environment.merging([
            "KIYI_PARENT_PID": String(ProcessInfo.processInfo.processIdentifier)
        ]) { _, new in new }
        process.terminationHandler = { [weak self] proc in
            Task { @MainActor in
                guard let self, self.child === proc else { return }
                self.engineExited()
            }
        }
        do {
            try process.run()
            child = process
            connecting = true
            phase = .starting
            notice = nil
            let startupDelay = policy.startup
            startupTask = Task { [weak self] in
                try? await Task.sleep(for: startupDelay)
                guard !Task.isCancelled, let self, self.child === process, process.isRunning else { return }
                self.test()
            }
        } catch {
            stop(error: "Unable to start the proxy.")
        }
    }

    private func engineExited() {
        // Never loop on a missing engine or an initial port conflict.
        let now = ContinuousClock.now
        crashes.removeAll { $0.duration(to: now) >= policy.restartWindow }
        guard previouslyHealthy, crashes.count < policy.restart.count else {
            stop(error: "Proxy stopped. Check whether port 18743 is in use.")
            return
        }
        alerts?.receive(.pause)
        let delay = policy.restart[crashes.count]
        crashes.append(now)
        startupTask?.cancel()
        checkTask?.cancel()
        checkTask = nil
        retries = 0
        handoff = nil
        retestPending = false
        fallback = nil
        relay?.end()
        resetEngine()
        connecting = true
        phase = .starting
        relay?.begin(self)
        startupTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.child == nil else { return }
            self.launch()
        }
    }

    private func handle(_ event: ConnectivityEvent) {
        clearDiagnostics()
        alerts?.receive(.pause)
        switch event {
        case .sleep: sleeping = true
        case .wake: sleeping = false
        case .unavailable: online = false
        case .available: online = true
        }
        // Startup and Discord handoff can defer the check. Count quiet time
        // from the last path change, even when no check can be scheduled yet.
        settleUntil = reachable ? ContinuousClock.now.advanced(by: policy.settle) : nil
        checkTask?.cancel()
        checkTask = nil
        retries = 0
        // Let a verified Discord restart finish, even if a notification arrives
        // between the graceful quit and launching the replacement process.
        if handoff != nil {
            retestPending = true
            return
        }
        guard reachable else {
            suspendChecks()
            return
        }
        if phase != .starting, child?.isRunning == true {
            // A request on the old path can stall until its timeout. Invalidate
            // it before waiting for the new path to settle.
            cancelProbe()
            runCheck()
        }
    }

    private func cancelProbe() {
        let old = probe
        probe = nil
        if let old, old.isRunning { old.terminate() }
    }

    private func suspendChecks() {
        guard child?.isRunning == true else { return }
        startupTask?.cancel()
        cancelProbe()
        pendingDesktopLaunch = false
        fallback = nil
        connecting = false
        results.removeAll()
        phase = .limited
        alerts?.receive(sleeping ? .pause : .problem)
    }

    private func scheduleCheck(after delay: Duration) {
        checkTask?.cancel()
        checkTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            self.checkTask = nil
            self.runCheck()
        }
    }

    // Keep the engine ready between requesting a graceful quit and relaunching.
    // Stop invalidates both waiting callers and an in-flight handoff.
    func beginHandoff() async -> UUID? {
        let expected = generation
        for _ in 0..<260 {
            guard !Task.isCancelled, generation == expected else { return nil }
            if !phase.busy && checkTask == nil && handoff == nil { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        guard !Task.isCancelled, generation == expected, canRelay, handoff == nil else { return nil }
        let token = UUID()
        handoff = token
        return token
    }

    func endHandoff(_ token: UUID) {
        guard handoff == token else { return }
        handoff = nil
        if retestPending {
            retestPending = false
            test(manual: manualPending)
        }
    }

    func test(manual: Bool = false) {
        if manual {
            guard phase.started, !phase.busy, !diagnosing else { return }
            manualPending = true
        }
        checkTask?.cancel()
        checkTask = nil
        retries = 0
        runCheck()
    }

    private func runCheck() {
        if handoff != nil {
            retestPending = true
            return
        }
        guard child?.isRunning == true, probe == nil else { return }
        guard reachable else { clearDiagnostics(); suspendChecks(); return }
        results.removeAll()
        phase = .checking
        if let settleUntil {
            let remaining = ContinuousClock.now.duration(to: settleUntil)
            if remaining > .zero {
                scheduleCheck(after: remaining)
                return
            }
            self.settleUntil = nil
        }
        alerts?.receive(.pause)
        let manual = manualPending
        clearDiagnostics()
        if manual {
            diagnosing = true
            diagnostics.start { [weak self] result in
                self?.manualResult = result
                self?.diagnosing = false
            }
        }
        check(.api)
    }

    private func check(_ target: Probe) {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = curl
        process.arguments = target.arguments(for: engine)
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] proc in
            // A successful WebSocket upgrade can stay open until curl times out.
            let output = pipe.fileHandleForReading.readDataToEndOfFile()
            let measurement = Measurement(String(decoding: output, as: UTF8.self), exitStatus: proc.terminationStatus)
            Task { @MainActor in
                guard let self, self.probe === proc else { return }
                self.probe = nil
                self.results[target] = measurement
                if target == .api {
                    self.check(.gateway)
                } else {
                    self.evaluate()
                }
            }
        }
        do {
            probe = process
            try process.run()
        } catch {
            probe = nil
            pendingDesktopLaunch = false
            connecting = false
            phase = .limited
            alerts?.receive(.problem)
        }
    }

    private func evaluate() {
        let success = Probe.allCases.allSatisfy { results[$0]?.code == $0.expected }
        // A manual retest must never tear down a running client's TCP sessions.
        if connecting && !success, let next = fallback {
            fallback = nil
            let openDesktop = pendingDesktopLaunch
            resetEngine()
            pendingDesktopLaunch = openDesktop
            activeProfile = next
            launch()
            return
        }
        fallback = nil
        connecting = false
        phase = success ? .running : .limited
        if success {
            alerts?.receive(.reset)
            previouslyHealthy = true
            retries = 0
            defaults.set(activeProfile.rawValue, forKey: "lastWorking")
        } else if connectivity != nil, reachable, retries < policy.retry.count {
            let delay = policy.retry[retries]
            retries += 1
            scheduleCheck(after: delay)
        } else {
            alerts?.receive(.problem)
        }
        let openDesktop = pendingDesktopLaunch
        pendingDesktopLaunch = false
        guard success, let child, openDesktop else { return }
        Task {
            guard self.child === child, let token = await self.beginHandoff() else { return }
            defer { self.endHandoff(token) }
            guard self.child === child, self.canRelay else { return }
            guard NSRunningApplication.runningApplications(
                withBundleIdentifier: DiscordLauncher.bundleIdentifier
            ).isEmpty else {
                self.notice = "Quit Discord with ⌘Q, then try again."
                return
            }
            do {
                try await DiscordLauncher.launch(using: self.engine) {
                    guard self.child === child, self.canRelay else { return false }
                    self.relay?.markOwnLaunch()
                    return true
                }
            } catch {
                guard self.child === child else { return }
                self.relay?.cancelOwnLaunch()
                self.notice = "Could not open Discord. Check the Applications folder."
            }
        }
    }
}
