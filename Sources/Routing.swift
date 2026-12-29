import AppKit
import Security

enum DiscordLauncher {
    static let bundleIdentifier = "com.hnc.Discord"
    static let url = URL(fileURLWithPath: "/Applications/Discord.app")

    // Both the stable launcher and its versioned client must belong to Discord.
    // Match the team, not a particular leaf certificate, to allow renewal.
    private static let requirement: SecRequirement? = {
        let rule = """
        identifier "\(bundleIdentifier)" and anchor apple generic and
        certificate leaf[subject.OU] = "53Q6R32WPB" and
        certificate leaf[field.1.2.840.113635.100.6.1.13] exists
        """
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess
        else { return nil }
        return requirement
    }()

    static func trustedBundle(at location: URL) -> Bool {
        var code: SecStaticCode?
        guard let requirement,
              SecStaticCodeCreateWithPath(location as CFURL, [], &code) == errSecSuccess,
              let code else { return false }
        return SecStaticCodeCheckValidity(code, [], requirement) == errSecSuccess
    }

    static func trustedProcess(_ pid: pid_t) -> Bool {
        guard let requirement, pid > 0 else { return false }
        var code: SecCode?
        let attributes = [kSecGuestAttributePid as String: NSNumber(value: pid)]
        guard SecCodeCopyGuestWithAttributes(nil, attributes as CFDictionary, [], &code) == errSecSuccess,
              let code else { return false }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }

    @MainActor
    static func launch(using engine: Engine, whileReady: @MainActor () -> Bool) async throws {
        let verified = await Task.detached { trustedBundle(at: url) }.value
        guard verified else { throw CocoaError(.fileReadNoPermission) }
        guard !Task.isCancelled, whileReady() else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.arguments = engine.desktop
        config.environment = engine.environment
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
    }
}
