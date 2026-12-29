import Foundation

@MainActor
private final class TestAlertDelivery: AlertDelivery {
    var granted = false
    var requests = 0
    var deliveries: [ContinuousClock.Instant] = []
    var visible = false
    var holdDelivery = false
    var pending: CheckedContinuation<Void, Never>?

    func requestPermission() async throws -> Bool {
        requests += 1
        return granted
    }

    func deliver() async throws {
        if holdDelivery {
            await withCheckedContinuation { pending = $0 }
        }
        deliveries.append(.now)
        visible = true
    }

    func clear() { visible = false }
}

@MainActor
enum AlertsTests {
    static func run() async throws {
        let id = "kiyi.alerts." + UUID().uuidString
        let defaults = UserDefaults(suiteName: id)!
        defer { defaults.removePersistentDomain(forName: id) }
        let delivery = TestAlertDelivery()
        let delay = Duration.milliseconds(40)
        let alerts = ConnectionAlerts(defaults: defaults, delivery: delivery, delay: delay)

        func wait(_ message: String, until ready: () -> Bool) async throws {
            for _ in 0..<200 {
                if ready() { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            fatalError(message)
        }

        alerts.receive(.problem)
        try await Task.sleep(for: delay * 3)
        precondition(!alerts.enabled && delivery.requests == 0 && delivery.deliveries.isEmpty)
        await alerts.setEnabled(true)
        precondition(!alerts.enabled && alerts.denied && !alerts.requesting && !alerts.failed)
        precondition(!defaults.bool(forKey: "connectionAlerts") && delivery.requests == 1)
        delivery.granted = true
        await alerts.setEnabled(true)
        precondition(alerts.enabled && !alerts.denied && delivery.requests == 2)
        precondition(ConnectionAlerts(defaults: defaults, delivery: delivery).enabled)

        alerts.receive(.pause)
        try await Task.sleep(for: delay * 3)
        precondition(delivery.deliveries.isEmpty)
        let started = ContinuousClock.now
        for _ in 0..<10 { alerts.receive(.problem) }
        try await wait("Missing delayed alert") { delivery.visible }
        precondition(started.duration(to: delivery.deliveries[0]) >= delay)
        alerts.receive(.pause)
        alerts.receive(.problem)
        try await Task.sleep(for: delay * 3)
        precondition(delivery.visible && delivery.deliveries.count == 1)

        alerts.receive(.reset)
        precondition(!delivery.visible)
        alerts.receive(.problem)
        alerts.receive(.reset)
        try await Task.sleep(for: delay * 3)
        precondition(delivery.deliveries.count == 1)
        alerts.receive(.problem)
        try await wait("Recovery did not rearm alerts") { delivery.deliveries.count == 2 }
        await alerts.setEnabled(false)
        precondition(!alerts.enabled && !delivery.visible && !defaults.bool(forKey: "connectionAlerts"))

        // A system request may finish after opt-out even if its task was cancelled.
        delivery.holdDelivery = true
        await alerts.setEnabled(true)
        try await wait("Existing problem not reported on opt-in") { delivery.pending != nil }
        await alerts.setEnabled(false)
        delivery.pending?.resume()
        delivery.pending = nil
        try await wait("Held delivery did not finish") { delivery.deliveries.count == 3 }
        precondition(!delivery.visible)
        print("OK: alert opt-in, denial, delay, coalescing, pause, recovery and opt-out")
    }
}
