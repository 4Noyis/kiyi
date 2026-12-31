import AppKit
import SwiftUI

private let turquoise = Color(red: 0, green: 0.57, blue: 0.56)

private let startTint = Color(red: 0, green: 0.46, blue: 0.46)
private let stopTint = Color(red: 0.81, green: 0.16, blue: 0.22)

private struct Crest: Shape {
    var swell: CGFloat
    var animatableData: CGFloat {
        get { swell }
        set { swell = newValue }
    }
    func path(in rect: CGRect) -> Path { Path(Wave.path(in: rect, swell: swell)) }
}

private struct WaveMark: View {
    let connecting: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lifted = false

    var body: some View {
        Group {
            if connecting && !reduceMotion {
                Crest(swell: lifted ? -10 : 7)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                            lifted = true
                        }
                    }
                    .onDisappear { lifted = false }
            } else {
                Crest(swell: 0)
            }
        }
        .foregroundStyle(LinearGradient(colors: [Color.teal, turquoise], startPoint: .top, endPoint: .bottom))
        .frame(width: 34, height: 34)
        .accessibilityHidden(true)
    }
}

@MainActor
final class PanelDisclosure: ObservableObject {
    @Published var expanded = false

    // AppKit resizes the popover immediately. Animating the entire SwiftUI
    // layout would briefly center the old content in the new window bounds.
    func toggle() {
        expanded.toggle()
    }
}

// Resolve widths lazily so launching the menu extra never constructs a view.
@MainActor
enum LocalizedLayout {
    private static func width(_ text: String, _ font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    static let panelWidth: CGFloat = {
        let caption = width(String(localized: "Voice uses direct UDP."), .preferredFont(forTextStyle: .caption1))
        let button = width(String(localized: "Retest"), .preferredFont(forTextStyle: .callout))
        // Outer insets, spacing and the capsule's horizontal margins.
        return min(372, max(324, caption + button + 36 + 16 + 28))
    }()

    static let settingsWidth: CGFloat = {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize(for: .large))
        let labels = SettingsSection.allCases.map { width($0.title, font) }
        // Equal-width segments with room for the control and window insets.
        return min(510, max(460, (labels.max()! + 32) * CGFloat(labels.count) + 40))
    }()
}

struct Panel: View {
    @ObservedObject var session: Session
    @ObservedObject var disclosure: PanelDisclosure
    let openSettings: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var disclosureAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.22)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            header
                #if MENU_GEOMETRY_TEST
                .background(PanelMarker(.header))
                #endif
            profile
            toggleProxy
            if let message = session.notice {
                Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            footer
            if disclosure.expanded {
                details.transition(reduceMotion ? .identity :
                    .opacity.combined(with: .offset(y: -5)).animation(disclosureAnimation))
            }
        }
        .padding(18)
        .frame(width: LocalizedLayout.panelWidth)
        .background {
            // The menu bar window supplies the system material behind the controls.
            if reduceTransparency || contrast == .increased {
                Color(nsColor: .windowBackgroundColor)
            } else {
                RadialGradient(colors: [turquoise.opacity(scheme == .dark ? 0.23 : 0.15), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 235)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            WaveMark(connecting: session.connecting)
            Text(verbatim: "Kıyı").font(.title2.weight(.semibold))
            Spacer()
            HStack(spacing: 7) {
                Circle().fill(statusColor).frame(width: 7, height: 7).accessibilityHidden(true)
                Text(session.phase.label).font(.callout.weight(.medium))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Kıyı"))
        .accessibilityValue(Text(verbatim: session.phase.label))
        .accessibilityAddTraits(.isHeader)
    }

    private var profile: some View {
        HStack {
            Text("Profile").fontWeight(.medium).accessibilityHidden(true)
            Spacer()
            ProfileSelector(selection: $session.profile)
                .accessibilityHint(session.phase.started ? Text("Stop the proxy to change profiles.") : Text(""))
                .disabled(session.phase.started)
                .modifier(ProfileSurface())
        }
    }

    private var toggleProxy: some View {
        Button {
            if session.phase.started { session.stop() } else { session.start() }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: session.phase.started ? "stop.fill" : "power").accessibilityHidden(true)
                Text(session.phase.started ? "Stop" : "Start")
            }
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity, minHeight: 28)
        }
        .controlSize(.large)
        .buttonBorderShape(.capsule)
        .modifier(GlassButton(prominent: true))
        .tint(session.phase.started ? stopTint : startTint)
        .accessibilityLabel(session.phase.started ? Text("Stop Proxy") : Text("Start Proxy"))
    }

    @ViewBuilder private var footer: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 10) { actions }
        } else {
            actions
        }
    }

    private var actions: some View {
        HStack {
            Button(action: disclosure.toggle) {
                HStack(spacing: 6) {
                    Text("Details")
                    Image(systemName: "chevron.down")
                        .font(.caption.bold())
                        .rotationEffect(.degrees(disclosure.expanded ? 180 : 0))
                        .animation(disclosureAnimation, value: disclosure.expanded)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 4)
                .frame(minHeight: 20)
                #if MENU_GEOMETRY_TEST
                .background(PanelMarker(.details))
                #endif
            }
            .buttonBorderShape(.capsule)
            .modifier(GlassButton())
            .keyboardShortcut("d")
            .accessibilityValue(disclosure.expanded ? Text("Expanded") : Text("Collapsed"))
            Spacer()
            Button(action: openSettings) {
                Label("Settings", systemImage: "gearshape").labelStyle(.iconOnly).frame(width: 20, height: 20)
            }
            .buttonBorderShape(.circle)
            .modifier(GlassButton())
            .accessibilityLabel("Settings")
            .help("Settings")
            .keyboardShortcut(",")
            Button {
                session.stop()
                NSApp.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power").labelStyle(.iconOnly).frame(width: 20, height: 20)
            }
            .buttonBorderShape(.circle)
            .modifier(GlassButton())
            .accessibilityLabel("Quit")
            .help("Quit")
            .keyboardShortcut("q")
        }
    }

    private var details: some View {
        VStack(spacing: 10) {
            Divider()
            HStack {
                Text("Local proxy")
                Spacer()
                Text(verbatim: session.engine.endpoint).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            if session.phase.started {
                HStack {
                    Text("Active profile")
                    Spacer()
                    Text(verbatim: session.activeProfile.title)
                }
                .accessibilityElement(children: .combine)
            }
            result("API", probe: .api)
            result("Gateway", probe: .gateway)
            if let issue = session.issue {
                Label {
                    Text(issue.guidance)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        .accessibilityHidden(true)
                }
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            HStack {
                Text("Voice uses direct UDP.").font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Retest") { session.test(manual: true) }
                    .buttonBorderShape(.capsule)
                    .modifier(GlassButton())
                    .help("Retest also checks Apple over HTTPS and resolves two Discord names using system DNS.")
                    .fixedSize()
                    .keyboardShortcut("r")
                    .disabled(!session.canRetest)
            }
        }
        .font(.callout)
    }

    private var statusColor: Color {
        switch session.phase {
        case .stopped: return .secondary
        case .starting, .checking, .running: return turquoise
        case .failed, .limited: return .orange
        }
    }

    private func result(_ name: String, probe: Probe) -> some View {
        HStack {
            Text(verbatim: name)
            Spacer()
            if let measurement = session.results[probe] {
                let code = measurement.code
                if let ms = measurement.milliseconds {
                    Text(verbatim: "\(ms) ms").monospacedDigit().foregroundStyle(.secondary)
                }
                if code == 0 {
                    Text("No response")
                } else {
                    Text(verbatim: "HTTP \(code)").monospacedDigit()
                }
                Image(systemName: code == probe.expected ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(code == probe.expected ? turquoise : Color.orange)
            } else {
                Text(verbatim: "—").foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: probe.accessibilityValue(for: session.results[probe])))
    }
}

extension Probe {
    // Announce the outcome before the HTTP code and timing in a single stop.
    func accessibilityValue(for measurement: Measurement?) -> String {
        guard let measurement else { return String(localized: "Not tested") }
        let outcome = measurement.code == expected ? String(localized: "Passed") : String(localized: "Failed")
        let response = measurement.code == 0 ? String(localized: "No response") : "HTTP \(measurement.code)"
        var parts = [outcome, response]
        if let ms = measurement.milliseconds { parts.append("\(ms) ms") }
        return parts.joined(separator: ", ")
    }
}

private struct ProfileSelector: View {
    @Binding var selection: Profile
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @FocusState private var focused: Profile?

    // Keep the track independent of the selected label's intrinsic size.
    private let width: CGFloat = 62
    private let profiles = Profile.allCases
    private var index: Int { profiles.firstIndex(of: selection)! }

    private func label(_ profile: Profile) -> some View {
        Text(verbatim: profile.title).font(.body.weight(.medium))
            .frame(width: width, height: 28)
    }

    private var indicator: some View {
        let offset = CGFloat(index) * width
        return Capsule().fill(startTint).frame(width: width, height: 28)
            .overlay(alignment: .leading) {
                // Clip the white labels to the highlight while keeping the text stationary.
                HStack(spacing: 0) {
                    ForEach(profiles, id: \.self) { label($0) }
                }
                .fixedSize()
                .foregroundStyle(.white)
                .offset(x: -offset)
            }
            .clipShape(Capsule())
            #if MENU_GEOMETRY_TEST
            .background(PanelMarker(.selection))
            #endif
            .offset(x: offset)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: index)
            .allowsHitTesting(false)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(profiles, id: \.self) { profile in
                Button {
                    if selection != profile { selection = profile }
                } label: {
                    label(profile).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($focused, equals: profile)
            }
        }
        .onMoveCommand { direction in
            guard enabled, direction == .left || direction == .right else { return }
            let next = index + (direction == .left ? -1 : 1)
            guard profiles.indices.contains(next) else { return }
            selection = profiles[next]
            focused = selection
        }
        .overlay(alignment: .leading) { indicator }
        .opacity(enabled ? 1 : 0.65)
        .accessibilityRepresentation {
            Picker("Profile", selection: $selection) {
                ForEach(profiles, id: \.self) { Text(verbatim: $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .disabled(!enabled)
        }
    }
}

private struct ProfileSurface: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *), contrast == .standard, !opaque {
            content.padding(2).glassEffect(.regular, in: .capsule)
        } else {
            content.padding(2)
                .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
                .overlay(Capsule().stroke(.secondary, lineWidth: 1).allowsHitTesting(false))
        }
    }
}

private struct GlassButton: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var prominent = false

    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *), contrast == .standard, !opaque {
            if prominent {
                content.buttonStyle(.glassProminent)
            } else {
                content.buttonStyle(.glass)
            }
        } else if prominent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

private extension ConnectionIssue {
    var guidance: LocalizedStringKey {
        switch self {
        case .offline: return "No network connection. Reconnect to Wi-Fi or Ethernet."
        case .tool: return "Checks could not run. Quit and reopen Kıyı."
        case .unavailable: return "Apple and Discord did not respond. Check your internet connection in a browser."
        case .dns: return "A Discord hostname could not be resolved. Check DNS on this network."
        case .tls: return "A secure connection failed. Check the date and time on your Mac."
        case .proxy: return "Proxy connection failed. Stop and restart Kıyı’s proxy."
        case .timeout: return "Discord checks timed out. Wait a moment and retest."
        case .api: return "The Discord API check failed. Check Discord Status for API issues."
        case .gateway: return "The Gateway check failed. Try another network for WebSocket access."
        case .limited: return "Discord is limiting requests. Wait a few minutes before retesting."
        case .server: return "Discord returned a server error. Check Discord Status."
        case .both: return "Both Discord checks failed. Try another profile when it is safe to disconnect."
        }
    }
}
