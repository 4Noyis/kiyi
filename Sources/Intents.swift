import AppIntents
import Foundation

/// All actions use the existing menu session. Never spawn a second proxy.
@MainActor
enum ProxyActions {
    static weak var session: Session?

    static func perform(_ action: Action) throws -> String {
        guard let session else { throw ActionError.unavailable }
        switch action {
        case .start: session.start()
        case .stop: session.stop()
        case .status: break
        }
        return session.phase.label
    }

    enum Action { case start, stop, status }
    enum ActionError: LocalizedError {
        case unavailable
        var errorDescription: String? { String(localized: "Open Kıyı and try again.") }
    }
}

struct StartProxyIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Proxy"
    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try ProxyActions.perform(.start))
    }
}

struct StopProxyIntent: AppIntent {
    static let title: LocalizedStringResource = "Stop Proxy"
    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try ProxyActions.perform(.stop))
    }
}

struct ProxyStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Proxy Status"
    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try ProxyActions.perform(.status))
    }
}

struct KiyiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartProxyIntent(), phrases: ["Start \(.applicationName) proxy"],
                    shortTitle: "Start Proxy", systemImageName: "play.fill")
        AppShortcut(intent: StopProxyIntent(), phrases: ["Stop \(.applicationName) proxy"],
                    shortTitle: "Stop Proxy", systemImageName: "stop.fill")
        AppShortcut(intent: ProxyStatusIntent(), phrases: ["Check \(.applicationName) status"],
                    shortTitle: "Get Proxy Status", systemImageName: "waveform")
    }
}
