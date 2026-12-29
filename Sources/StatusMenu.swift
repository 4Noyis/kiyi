import AppKit
import Combine
import SwiftUI

/// The status item outlives the panel. Its observers never start a new session.
@MainActor
final class StatusMenu: NSObject, NSPopoverDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let disclosure = PanelDisclosure()
    private let session: Session
    private let settings: SettingsWindow
    private var observation: AnyCancellable?
    private var keyboard: Any?
    private(set) var popover: NSPopover?

    init(session: Session, settings: SettingsWindow) {
        self.session = session
        self.settings = settings
        super.init()
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(togglePanel)
        observation = session.$phase.removeDuplicates().sink { [weak button] phase in
            guard let button else { return }
            button.image = (phase == .limited || phase == .failed) ? Self.warning : Self.wave
            button.appearsDisabled = phase == .stopped
            button.toolTip = "Kıyı · " + phase.label
            button.setAccessibilityLabel("Kıyı")
            button.setAccessibilityValue(phase.label)
        }
    }

    @objc private func togglePanel() {
        guard let button = item.button else { return }
        if let popover, popover.isShown {
            popover.performClose(nil)
            return
        }
        guard button.window != nil, !button.bounds.isEmpty else { return }
        removeKeyboardMonitor()
        let panel = Panel(session: session, disclosure: disclosure) { [weak self] in
            self?.openSettings()
        }
        let host = NSHostingController(rootView: panel)
        host.sizingOptions = [.preferredContentSize]
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.delegate = self
        popover.contentViewController = host
        self.popover = popover
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if popover.isShown, let window = host.view.window {
            window.makeKey()
            // Scope shortcuts to this popover. No global event tap or input permission.
            keyboard = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak window] event in
                guard let self, let window, event.window === window else { return event }
                return self.handle(event) ? nil : event
            }
        } else if self.popover === popover {
            self.popover = nil
        }
    }

    func handle(_ event: NSEvent) -> Bool {
        guard let popover, popover.isShown else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == 53 && modifiers.isEmpty {
            popover.performClose(nil)
            return true
        }
        guard modifiers == .command else { return false }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "d":
            if !event.isARepeat { disclosure.toggle() }
        case "r":
            if !event.isARepeat, session.canRetest { session.test(manual: true) }
        case ",": openSettings()
        default: return false
        }
        return true
    }

    private func openSettings() {
        popover?.performClose(nil)
        settings.show()
    }

    func popoverDidClose(_ notification: Notification) {
        guard let closed = notification.object as? NSPopover, closed === popover else { return }
        removeKeyboardMonitor()
        popover = nil
    }

    private func removeKeyboardMonitor() {
        if let keyboard { NSEvent.removeMonitor(keyboard) }
        keyboard = nil
    }

    private static let wave = symbol(warning: false)
    private static let warning = symbol(warning: true)

    private static func symbol(warning: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 21, height: 18), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let frame = warning ? CGRect(x: 0, y: 2, width: 16, height: 16) : rect
            context.addPath(Wave.path(in: frame))
            context.setFillColor(NSColor.black.cgColor)
            context.fillPath()
            if warning {
                context.addPath(CGPath(roundedRect: CGRect(x: 18, y: 3, width: 2, height: 7),
                                       cornerWidth: 1, cornerHeight: 1, transform: nil))
                context.fillPath()
                context.fillEllipse(in: CGRect(x: 18, y: 11.5, width: 2, height: 2))
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
