// Keep the controller's allowlist independent of the runner and appcast.
struct SignedUpgradePair {
    let source: (build: String, version: String)
    let target: (build: String, version: String)

    init?(_ pair: String) {
        switch pair {
        case "24-25":
            source = ("24", "1.5.3")
            target = ("25", "1.5.4")
        case "25-26":
            source = ("25", "1.5.4")
            target = ("26", "1.7.0")
        case "26-28":
            source = ("26", "1.7.0")
            target = ("28", "1.8.0")
        default:
            return nil
        }
    }

    var filename: String { "Kiyi-\(target.version)-arm64.zip" }
    var archive: String { "https://github.com/4Noyis/kiyi/releases/download/v\(target.version)/\(filename)" }

    func accepts(channel: String?, build: String, url: String?) -> Bool {
        channel == nil && build == target.build && url == archive
    }
}

#if SIGNED_UPGRADE
import AppKit
import Sparkle

// Only the external test controller uses loopback. The installed app stays intact.
@MainActor
final class SignedUpgrade: NSObject, SPUUpdaterDelegate {
    let server: URL
    let pair: SignedUpgradePair

    init(server: URL, pair: SignedUpgradePair) {
        self.server = server
        self.pair = pair
    }

    func accepts(_ item: SUAppcastItem) -> Bool {
        pair.accepts(channel: item.channel, build: item.versionString, url: item.fileURL?.absoluteString)
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        server.appendingPathComponent("appcast.xml").absoluteString
    }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem,
                 updateCheck: SPUUpdateCheck) throws {
        guard accepts(item) else { throw CocoaError(.fileReadCorruptFile) }
    }

    func updater(_ updater: SPUUpdater, willDownloadUpdate item: SUAppcastItem,
                 with request: NSMutableURLRequest) {
        guard accepts(item), request.url?.absoluteString == pair.archive else { fatalError("Wrong release URL") }
        request.url = server.appendingPathComponent(pair.filename)
    }
}
#endif
