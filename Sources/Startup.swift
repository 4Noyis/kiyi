import ServiceManagement
import SwiftUI

@MainActor
protocol LoginService {
    var status: SMAppService.Status { get }
    func setEnabled(_ enabled: Bool) throws
}

struct SystemLogin: LoginService {
    var status: SMAppService.Status { SMAppService.mainApp.status }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}

@MainActor
final class Startup: ObservableObject {
    private let service: LoginService
    @Published private(set) var status: SMAppService.Status
    @Published private(set) var failed = false

    convenience init() { self.init(service: SystemLogin()) }

    init(service: LoginService) {
        self.service = service
        status = service.status
    }

    var requested: Bool { status == .enabled || status == .requiresApproval }

    func refresh() { status = service.status }

    func setEnabled(_ enabled: Bool) {
        do {
            try service.setEnabled(enabled)
            failed = false
        } catch {
            failed = true
        }
        refresh()
    }
}

struct StartupControls: View {
    @StateObject private var startup = Startup()
    @AppStorage("connectOnLaunch") private var connect = true

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            PreferenceToggle("Open at login", isOn: Binding(get: { startup.requested }, set: startup.setEnabled))
            PreferenceToggle("Connect on launch", isOn: $connect)
            if startup.status == .requiresApproval {
                Button("Allow in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if startup.failed {
                Text("Could not change the login item. Check System Settings.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .onAppear { startup.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            startup.refresh()
        }
    }
}

struct PreferenceToggle: View {
    let title: LocalizedStringKey
    @Binding var enabled: Bool

    init(_ title: LocalizedStringKey, isOn: Binding<Bool>) {
        self.title = title
        _enabled = isOn
    }

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: $enabled)
                .labelsHidden()
                .accessibilityLabel(Text(title))
        }
        .accessibilityElement(children: .combine)
    }
}
