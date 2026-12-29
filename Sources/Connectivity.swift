import AppKit
import Network

enum ConnectivityEvent {
    case sleep, wake, unavailable, available
}

@MainActor
protocol ConnectivitySource: AnyObject {
    func start(_ receive: @escaping @MainActor (ConnectivityEvent) -> Void)
    func stop()
}

/// Monitor only while the user has an active session. Keep no network identifiers.
@MainActor
final class ConnectivityMonitor: ConnectivitySource {
    private let center: NotificationCenter
    private var observations: [NSObjectProtocol] = []
    private var monitor: NWPathMonitor?
    private var previous: NWPath?

    init(center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.center = center
    }

    func start(_ receive: @escaping @MainActor (ConnectivityEvent) -> Void) {
        stop()
        let source = NWPathMonitor()
        monitor = source
        for (name, event) in [(NSWorkspace.willSleepNotification, ConnectivityEvent.sleep),
                              (NSWorkspace.didWakeNotification, .wake)] {
            observations.append(center.addObserver(forName: name, object: nil, queue: .main) {
                [weak self, weak source] _ in
                MainActor.assumeIsolated {
                    guard let source, self?.monitor === source else { return }
                    receive(event)
                }
            })
        }
        source.pathUpdateHandler = { [weak self, weak source] path in
            MainActor.assumeIsolated {
                guard let self, let source, self.monitor === source else { return }
                let old = self.previous
                self.previous = path
                // The first usable path is already covered by the startup probes.
                guard old != path, old != nil || path.status == .unsatisfied else { return }
                receive(path.status == .unsatisfied ? .unavailable : .available)
            }
        }
        source.start(queue: .main)
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        previous = nil
        observations.forEach { center.removeObserver($0) }
        observations.removeAll()
    }
}

struct RecoveryPolicy {
    var settle: Duration = .milliseconds(1500)
    var retry: [Duration] = [.seconds(3), .seconds(10)]
    var restart: [Duration] = [.seconds(1), .seconds(3), .seconds(10)]
    var startup: Duration = .milliseconds(500)
    var restartWindow: Duration = .seconds(60)
}
