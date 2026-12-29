import AppKit
import SwiftUI

/// One launch event can request at most one graceful restart. Never adopt
/// an app that was already open when the proxy session began.
struct LaunchGate {
    private let since: Date
    private let existing: Set<pid_t>
    private var seen: Set<pid_t> = []
    private var pendingLaunch: Date?
    private var recentRestarts: [Date] = []

    init(since: Date, existing: Set<pid_t>) {
        self.since = since
        self.existing = existing
    }

    mutating func accept(pid: pid_t, launched: Date, now: Date, isLauncher: Bool = false) -> Bool {
        guard pid > 0, launched >= since, !existing.contains(pid),
              (0..<30).contains(now.timeIntervalSince(launched)),
              seen.insert(pid).inserted else { return false }
        if let pendingLaunch {
            guard launched >= pendingLaunch else { return false }
            if launched.timeIntervalSince(pendingLaunch) < 20 {
                // macOS can report just the versioned client or its launcher first.
                // Consume the managed client once, so a new user launch can proceed.
                if !isLauncher { self.pendingLaunch = nil }
                return false
            }
            self.pendingLaunch = nil
        }
        // Bound recursive launches even if an updater produces unexpected extra PIDs.
        recentRestarts.removeAll { !(0..<20).contains(now.timeIntervalSince($0)) }
        return recentRestarts.count < 3
    }

    mutating func suppressRelayLaunch(at now: Date) {
        pendingLaunch = now
        recentRestarts.append(now)
    }

    mutating func cancelRelayLaunch() {
        if let pendingLaunch, recentRestarts.last == pendingLaunch {
            recentRestarts.removeLast()
        }
        pendingLaunch = nil
    }
}

@MainActor
final class DiscordRelay {
    private let center = NSWorkspace.shared.notificationCenter
    private var token: NSObjectProtocol?
    private var gate: LaunchGate?
    private var restart: Task<Void, Never>?
    private weak var session: Session?

    func begin(_ session: Session) {
        end()
        self.session = session
        let existing = NSRunningApplication.runningApplications(withBundleIdentifier: DiscordLauncher.bundleIdentifier)
        gate = LaunchGate(since: Date(), existing: Set(existing.map(\.processIdentifier)))
        token = center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification,
                                   object: nil, queue: .main) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == DiscordLauncher.bundleIdentifier else { return }
            Task { @MainActor in self?.received(app) }
        }
    }

    func end() {
        if let token { center.removeObserver(token) }
        token = nil
        restart?.cancel()
        restart = nil
        gate = nil
        session = nil
    }

    func markOwnLaunch() { gate?.suppressRelayLaunch(at: Date()) }

    func cancelOwnLaunch() { gate?.cancelRelayLaunch() }

    private func received(_ app: NSRunningApplication) {
        guard let launched = app.launchDate, !app.isTerminated,
              gate?.accept(pid: app.processIdentifier, launched: launched, now: Date(),
                           isLauncher: app.bundleURL?.path == DiscordLauncher.url.path) == true else { return }
        // An updater may have exited between the first and second launch.
        restart?.cancel()
        restart = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard !Task.isCancelled, let self, let session = self.session else { return }
            guard !app.isTerminated, let token = await session.beginHandoff() else { return }
            defer { session.endHandoff(token) }
            guard !Task.isCancelled, session.canRelay, !app.isTerminated else { return }
            let pid = app.processIdentifier
            let verified = await Task.detached {
                DiscordLauncher.trustedProcess(pid) && DiscordLauncher.trustedBundle(at: DiscordLauncher.url)
            }.value
            guard !Task.isCancelled, session.canRelay, !app.isTerminated,
                  (0..<30).contains(Date().timeIntervalSince(launched)) else { return }
            guard verified else {
                session.notice = "Could not open Discord. Check the Applications folder."
                return
            }
            guard app.terminate() else {
                session.notice = "Quit Discord with ⌘Q, then try again."
                return
            }
            for _ in 0..<100 {
                guard !Task.isCancelled else { return }
                if app.isTerminated { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard !Task.isCancelled, session.canRelay else { return }
            guard app.isTerminated else {
                session.notice = "Quit Discord with ⌘Q, then try again."
                return
            }
            guard NSRunningApplication.runningApplications(
                withBundleIdentifier: DiscordLauncher.bundleIdentifier
            ).allSatisfy(\.isTerminated) else { return }
            do {
                try await DiscordLauncher.launch(using: session.engine) {
                    guard session.canRelay else { return false }
                    self.markOwnLaunch()
                    return true
                }
            } catch {
                if !Task.isCancelled {
                    self.cancelOwnLaunch()
                    session.notice = "Could not open Discord. Check the Applications folder."
                }
            }
        }
    }
}
