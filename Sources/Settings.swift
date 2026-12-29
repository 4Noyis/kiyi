import AppKit
import SwiftUI

private final class PreferencesWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let alerts: ConnectionAlerts
    private(set) var window: NSWindow?

    init(alerts: ConnectionAlerts) {
        self.alerts = alerts
    }

    func show() {
        let window = prepare()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func prepare() -> NSWindow {
        if let window { return window }
        let host = NSHostingController(rootView: SettingsView(alerts: alerts))
        let window = PreferencesWindow(contentViewController: host)
        window.title = String(localized: "Kıyı Settings")
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(host.view.fittingSize)
        window.center()
        self.window = window
        return window
    }

    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        window = nil
    }
}

enum SettingsSection: CaseIterable {
    case general, notifications, guide
    var title: String {
        switch self {
        case .general: return String(localized: "General")
        case .notifications: return String(localized: "Notifications")
        case .guide: return String(localized: "Getting Started")
        }
    }
}

struct SettingsView: View {
    @ObservedObject var alerts: ConnectionAlerts
    @State var section: SettingsSection = .general
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 18) {
            Picker("Settings", selection: $section) {
                ForEach(SettingsSection.allCases, id: \.self) { section in
                    Text(section.title).tag(section)
                }
            }
            .labelsHidden()
            .accessibilityLabel("Settings")
            .pickerStyle(.segmented)
            .controlSize(.large)
            .modifier(SettingsGlass(capsule: true))
            VStack(alignment: .leading, spacing: 15) {
                switch section {
                case .general:
                    StartupControls()
                    Divider()
                    Text("Profile changes are available when the proxy is off.")
                    Text("In the panel, use ⌘D for Details, ⌘R to retest and Esc to close.")
                        .font(.callout)
                case .notifications:
                    Toggle("Persistent connection problems", isOn: Binding(
                        get: { alerts.enabled },
                        set: { value in Task { await alerts.setEnabled(value) } }
                    ))
                    .disabled(alerts.requesting)
                    .toggleStyle(.switch)
                    Divider()
                    Text("After retries end, Kıyı waits 15 seconds before sending one alert. Recovery, sleep and manual stops are silent.")
                    if alerts.denied {
                        Text("Allow Kıyı in System Settings → Notifications, then try again.")
                            .fontWeight(.medium)
                    } else if alerts.failed {
                        Text("Notifications are unavailable. Check System Settings.")
                            .fontWeight(.medium)
                    }
                case .guide:
                    step(1, "Quit Discord with ⌘Q before your first connection.")
                    step(2, "Start Kıyı with Auto and wait for Proxy on.")
                    step(3, "Open Discord normally. Kıyı restarts it once to apply the proxy.")
                    step(4, "If a check fails, open Details and choose Retest.")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 186, alignment: .topLeading)
            .padding(18)
            .modifier(SettingsGlass(capsule: false))
        }
        .padding(20)
        .frame(width: LocalizedLayout.settingsWidth)
        .background {
            if !opaque && contrast == .standard {
                RadialGradient(colors: [.teal.opacity(0.15), .clear], center: .topLeading, startRadius: 0, endRadius: 360)
            } else {
                Color(nsColor: .windowBackgroundColor)
            }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: String(number)).fontWeight(.semibold).monospacedDigit()
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SettingsGlass: ViewModifier {
    let capsule: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: capsule ? 24 : 18, style: .continuous)
        if #available(macOS 26.0, *), !opaque, contrast == .standard {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(Color(nsColor: .controlBackgroundColor), in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.65 : 0.12)))
        }
    }
}
