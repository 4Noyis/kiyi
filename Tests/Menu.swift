import AppKit
import SwiftUI

#if MENU_GEOMETRY_TEST
// Observe screen coordinates without requiring global Accessibility access.
struct PanelMarker: NSViewRepresentable {
    enum Target { case header, details, selection }
    let target: Target
    init(_ target: Target) { self.target = target }
    @MainActor static weak var selectionView: NSView?
    @MainActor static weak var titleView: NSView?
    @MainActor static weak var detailsView: NSView?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        switch target {
        case .header: Self.titleView = view
        case .details: Self.detailsView = view
        case .selection: Self.selectionView = view
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
#endif

/// Opt-in desktop test. Exercises the real status button in this process only.
@main
@MainActor
struct MenuTest {
    static func main() {
        setbuf(stdout, nil)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            await run()
            app.terminate(nil)
        }
        app.run()
    }

    private static func wait(_ message: String, until ready: () -> Bool) async {
        for _ in 0..<150 {
            if ready() { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
        fatalError(message)
    }

    #if MENU_GEOMETRY_TEST
    private static func click(_ point: NSPoint, in window: NSWindow) {
        precondition(window.isVisible, "Test popover closed before click")
        let events = [NSEvent.EventType.leftMouseDown, .leftMouseUp].map { type in
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        // Keep the synthetic down/up pair together ahead of unrelated input.
        for event in events.reversed() { NSApp.postEvent(event, atStart: true) }
    }

    private static func checkProfiles(_ session: Session, defaults: UserDefaults, menu: StatusMenu) async {
        guard let popover = menu.popover, let selection = PanelMarker.selectionView, let title = PanelMarker.titleView,
              let window = selection.window else { fatalError("Missing profile markers") }
        // Only the geometry probe needs the popover to survive outside clicks.
        let behavior = popover.behavior
        popover.behavior = .applicationDefined
        defer { popover.behavior = behavior }
        await wait("Profile window not ready") { window.isVisible && window.isKeyWindow }
        func frame() -> CGRect { selection.convert(selection.bounds, to: nil) }
        let start = frame()
        let header = window.convertToScreen(title.convert(title.bounds, to: nil))
        precondition(session.profile == .automatic && start.width > 0)
        var drift: CGFloat = 0
        for index in [1, 2, 0, 2, 1, 0] {
            let target = start.midX + CGFloat(index) * start.width
            var previous = frame().midX
            let sign: CGFloat = target > previous ? 1 : -1
            click(NSPoint(x: target, y: start.midY), in: window)
            // The click is queued. Measure the animation after the selection is delivered.
            let expected = Profile.allCases[index]
            await wait("Profile click did not select \(expected)") { session.profile == expected }
            let end = ContinuousClock.now.advanced(by: .seconds(1))
            var settled = 0
            while ContinuousClock.now < end && settled < 8 {
                try? await Task.sleep(for: .milliseconds(8))
                let current = frame()
                let now = window.convertToScreen(title.convert(title.bounds, to: nil))
                drift = max(drift, abs(now.maxY - header.maxY), abs(now.minX - header.minX),
                            abs(current.midY - start.midY), abs(current.width - start.width))
                precondition((current.midX - previous) * sign >= -1, "Selection reversed")
                precondition((target - current.midX) * sign >= -1, "Selection overshot")
                previous = current.midX
                settled = abs(previous - target) <= 1 ? settled + 1 : 0
            }
            precondition(settled == 8, "\(expected) stopped at \(previous), expected \(target)")
            precondition(session.profile == expected, "Unexpected profile after settling")
            precondition(defaults.string(forKey: "profile") == session.profile.rawValue)
        }
        // Reverse a transition before the indicator reaches the far segment.
        click(NSPoint(x: start.midX + 2 * start.width, y: start.midY), in: window)
        await wait("Power was not selected") { session.profile == .power }
        try? await Task.sleep(for: .milliseconds(65))
        click(NSPoint(x: start.midX, y: start.midY), in: window)
        await wait("Auto was not restored") { session.profile == .automatic }
        await wait("Interrupted transition did not settle") { abs(frame().midX - start.midX) <= 1 }
        try? await Task.sleep(for: .milliseconds(200))
        precondition(abs(frame().midX - start.midX) <= 1, "Indicator moved after settling")
        print("Profile layout drift:", drift)
        precondition(drift <= 1, "Profile selection changed the layout")
        session.phase = .running
        try? await Task.sleep(for: .milliseconds(100))
        click(NSPoint(x: start.midX + start.width, y: start.midY), in: window)
        try? await Task.sleep(for: .milliseconds(250))
        precondition(session.profile == .automatic, "Running profile changed")
        session.phase = .stopped
    }

    private static func checkDetails(_ menu: StatusMenu) async {
        try? await Task.sleep(for: .milliseconds(400))
        guard let title = PanelMarker.titleView, let details = PanelMarker.detailsView,
              let window = details.window else { fatalError("Missing layout markers") }
        func headerY() -> CGFloat {
            window.convertToScreen(title.convert(title.bounds, to: nil)).maxY
        }
        let baseline = headerY()
        var drift: CGFloat = 0
        for expanded in [true, false] {
            let point = details.convert(NSPoint(x: details.bounds.midX, y: details.bounds.midY), to: nil)
            click(point, in: window)
            let end = ContinuousClock.now.advanced(by: .milliseconds(400))
            while ContinuousClock.now < end {
                try? await Task.sleep(for: .milliseconds(8))
                drift = max(drift, abs(headerY() - baseline))
            }
            precondition(menu.disclosure.expanded == expanded, "Details click did not toggle")
        }
        print("Details header drift:", drift)
        precondition(drift <= 1, "Details moved the header")
    }
    #endif

    private static func checkProbeValues() {
        let passed = String(localized: "Passed")
        let failed = String(localized: "Failed")
        let noResponse = String(localized: "No response")
        precondition(Probe.api.accessibilityValue(for: nil) == String(localized: "Not tested"))
        precondition(Probe.api.accessibilityValue(for: Measurement("000 0", exitStatus: 28)) ==
                     "\(failed), \(noResponse)")
        precondition(Probe.api.accessibilityValue(for: Measurement("200 0.125")) ==
                     "\(passed), HTTP 200, 125 ms")
        let upgrade = Measurement("101 0.25", exitStatus: 28)
        precondition(Probe.gateway.accessibilityValue(for: upgrade) == "\(passed), HTTP 101, 250 ms")
        precondition(Probe.api.accessibilityValue(for: upgrade) == "\(failed), HTTP 101, 250 ms")
    }

    private static func run() async {
        checkProbeValues()
        if let language = ProcessInfo.processInfo.environment["KIYI_TEST_LANGUAGE"] {
            precondition(Bundle.main.preferredLocalizations.first == language, "Wrong menu language")
        }
        let id = "kiyi.menu.test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: id)!
        defaults.set(false, forKey: "connectOnLaunch")
        defer { defaults.removePersistentDomain(forName: id) }
        let session = Session(autoOpen: false, defaults: defaults, executable: nil)
        let alerts = ConnectionAlerts(defaults: defaults)
        let settings = SettingsWindow(alerts: alerts)
        let menu = StatusMenu(session: session, settings: settings)
        precondition(settings.window == nil && !alerts.enabled)
        func key(_ text: String, _ code: UInt16, flags: NSEvent.ModifierFlags = .command,
                 repeating: Bool = false, window: NSWindow? = nil) -> NSEvent {
            let target = window ?? menu.popover?.contentViewController?.view.window
            return NSEvent.keyEvent(with: .keyDown, location: .zero,
                                   modifierFlags: flags, timestamp: 0,
                                   windowNumber: target?.windowNumber ?? 0,
                                   context: nil, characters: text, charactersIgnoringModifiers: text,
                                   isARepeat: repeating, keyCode: code)!
        }
        precondition(!menu.handle(key("d", 2)))
        guard let button = menu.item.button else { fatalError("Missing menu item") }
        precondition(menu.popover == nil && button.image?.isTemplate == true)
        precondition(button.appearsDisabled && button.isEnabled)
        precondition(!button.isAccessibilityExpanded())
        let wave = button.image
        for phase in [Phase.starting, .checking, .running, .limited, .failed, .stopped] {
            session.phase = phase
            precondition(button.accessibilityLabel() == "Kıyı")
            precondition(button.accessibilityValue() as? String == phase.label)
            precondition(button.toolTip == "Kıyı · " + phase.label)
            precondition(button.appearsDisabled == (phase == .stopped) && button.isEnabled)
        }
        session.phase = .running
        precondition(!button.appearsDisabled && button.toolTip?.contains(Phase.running.label) == true)
        session.phase = .failed
        precondition(button.image !== wave && button.image?.isTemplate == true)
        session.phase = .stopped
        precondition(button.image === wave)
        await wait("Menu not ready") {
            button.window?.isVisible == true && button.window?.screen != nil && !button.bounds.isEmpty
        }
        // Let AppKit finish positioning the extra before the first synthetic click.
        try? await Task.sleep(for: .milliseconds(500))
        for cycle in 1...20 {
            let start = ContinuousClock.now
            button.performClick(nil)
            await wait("Panel failed to open on cycle \(cycle)") { menu.popover?.isShown == true }
            precondition(button.isAccessibilityExpanded())
            let viewHost = { [weak host = menu.popover?.contentViewController] in host }
            await wait("Missing panel size") { (viewHost()?.view.frame.height ?? 0) > 100 }
            if cycle == 1 {
                let compact = viewHost()!.view.frame.size
                print("First open", start.duration(to: .now), "compact", compact)
                precondition((324...372).contains(compact.width))
                precondition(abs(compact.width - LocalizedLayout.panelWidth) < 1)
                #if MENU_GEOMETRY_TEST
                await checkDetails(menu)
                await checkProfiles(session, defaults: defaults, menu: menu)
                #endif
                precondition(!menu.handle(key("d", 2, window: button.window)))
                precondition(!menu.handle(key("d", 2, flags: [.command, .control, .option])))
                precondition(!menu.handle(key("d", 2, flags: [.command, .shift])))
                precondition(!menu.handle(key("d", 2, flags: [])))
                precondition(menu.handle(key("d", 2, repeating: true)))
                precondition(menu.handle(key(",", 43, repeating: true)))
                precondition(menu.handle(key("\u{1b}", 53, flags: [], repeating: true)))
                precondition(!menu.disclosure.expanded && menu.popover?.isShown == true && settings.window == nil)
                precondition(menu.handle(key("r", 15)) && session.phase == .stopped)
                NSApp.postEvent(key("d", 2), atStart: true)
                await wait("Command-D not delivered") { menu.disclosure.expanded }
                await wait("Details clipped") { (viewHost()?.view.frame.height ?? 0) > compact.height + 70 }
                let expanded = viewHost()!.view.frame.size
                print("Expanded", expanded)
                session.results = [.api: Measurement("200 0.12"), .gateway: Measurement("000 0", exitStatus: 28)]
                session.phase = .limited
                precondition(session.issue == .gateway)
                await wait("Guidance clipped") { (viewHost()?.view.frame.height ?? 0) > expanded.height + 20 }
                print("With guidance", viewHost()!.view.frame.size)
                precondition(abs(viewHost()!.view.frame.width - compact.width) < 1)
                session.results[.gateway] = Measurement("101 0.06", exitStatus: 28)
                session.phase = .running
                precondition(session.issue == nil)
                session.stop()
                await wait("Stale issue") { (viewHost()?.view.frame.height ?? 999) <= expanded.height + 1 }
            } else if cycle == 2 {
                precondition(menu.disclosure.expanded)
                menu.disclosure.expanded = false
                await wait("Panel did not collapse") { (viewHost()?.view.frame.height ?? 999) < 300 }
            }
            if cycle == 1 {
                NSApp.postEvent(key("\u{1b}", 53, flags: []), atStart: true)
            } else if cycle.isMultiple(of: 2) {
                button.performClick(nil)
            } else {
                menu.popover?.performClose(nil)
            }
            await wait("Panel did not close") { menu.popover == nil }
            precondition(!button.isAccessibilityExpanded())
            await wait("Panel retained after close") { viewHost() == nil }
            precondition(session.phase == .stopped)
        }
        let window = settings.prepare()
        precondition(settings.prepare() === window && window.contentView != nil)
        print("Window", window.contentView!.frame.size)
        precondition(window.contentView!.frame.width == LocalizedLayout.settingsWidth)
        precondition(window.performKeyEquivalent(with: key("w", 13)))
        precondition(settings.window == nil)
        for section in SettingsSection.allCases {
            let content = SettingsView(alerts: alerts, section: section)
                .environment(\.colorScheme, .dark)
            let host = NSHostingView(rootView: content)
            host.appearance = NSAppearance(named: .accessibilityHighContrastDarkAqua)
            let size = host.fittingSize
            print("Settings", section, size)
            precondition((460...510).contains(size.width) && size.width == LocalizedLayout.settingsWidth && (240...460).contains(size.height))
        }
        precondition(!alerts.enabled && !alerts.requesting)
        NSStatusBar.system.removeStatusItem(menu.item)
        print("OK: lazy panel, Details resize, 20 releases, unchanged session")
    }
}
