import AppKit

@main
@MainActor
final class Kiyi: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = Kiyi()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private let alerts = ConnectionAlerts()
    private lazy var session = Session(relay: DiscordRelay(), connectivity: ConnectivityMonitor(), alerts: alerts)
    private let updater = KiyiUpdater()
    private var menu: StatusMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        ProxyActions.session = session
        menu = StatusMenu(session: session, settings: SettingsWindow(alerts: alerts))
        updater.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        ProxyActions.session = nil
        session.stop()
    }
}
