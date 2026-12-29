import Foundation
import Combine
import UserNotifications

@MainActor
protocol AlertDelivery {
    func requestPermission() async throws -> Bool
    func deliver() async throws
    func clear()
}

struct SystemAlerts: AlertDelivery {
    private let identifier = "kiyi.connection.problem"

    func requestPermission() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
    }

    func deliver() async throws {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Kıyı connection problem")
        content.body = String(localized: "Open Details in Kıyı to check the connection.")
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        try await UNUserNotificationCenter.current().add(request)
    }

    func clear() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}

@MainActor
final class ConnectionAlerts: ObservableObject {
    enum Signal { case reset, pause, problem }

    @Published private(set) var enabled: Bool
    @Published private(set) var requesting = false
    @Published private(set) var denied = false
    @Published private(set) var failed = false

    private let defaults: UserDefaults
    private let delivery: AlertDelivery
    private let delay: Duration
    private var timer: Task<Void, Never>?
    private var lastSignal = Signal.reset
    private var notified = false

    init(defaults: UserDefaults = .standard, delivery: AlertDelivery? = nil,
         delay: Duration = .seconds(15)) {
        self.defaults = defaults
        self.delivery = delivery ?? SystemAlerts()
        self.delay = delay
        enabled = defaults.bool(forKey: "connectionAlerts")
    }

    func setEnabled(_ value: Bool) async {
        guard !requesting else { return }
        denied = false
        failed = false
        if value {
            guard !enabled else { return }
            requesting = true
            defer { requesting = false }
            do {
                guard try await delivery.requestPermission() else { denied = true; return }
            } catch {
                failed = true
                return
            }
        }
        enabled = value
        defaults.set(value, forKey: "connectionAlerts")
        if value {
            receive(lastSignal)
        } else {
            cancel()
            notified = false
            delivery.clear()
        }
    }

    func receive(_ signal: Signal) {
        lastSignal = signal
        switch signal {
        case .reset:
            cancel()
            if notified { delivery.clear() }
            notified = false
        case .pause:
            cancel()
        case .problem:
            guard enabled, !notified, timer == nil else { return }
            timer = Task { [weak self, delay] in
                do { try await Task.sleep(for: delay) } catch { return }
                guard let self, !Task.isCancelled, self.enabled else { return }
                self.notified = true
                do {
                    try await self.delivery.deliver()
                    if !self.enabled || !self.notified { self.delivery.clear() }
                } catch {
                    if !Task.isCancelled { self.failed = true }
                }
                if !Task.isCancelled { self.timer = nil }
            }
        }
    }

    private func cancel() {
        timer?.cancel()
        timer = nil
    }
}
