import AppKit
import Sparkle

// Only the external test controller uses loopback. The installed app stays intact.
@MainActor
final class SignedUpgrade: NSObject, SPUUpdaterDelegate {
    let server: URL
    let archive = "https://github.com/4Noyis/kiyi/releases/download/v1.5.4/Kiyi-1.5.4-arm64.zip"

    init(server: URL) { self.server = server }

    func feedURLString(for updater: SPUUpdater) -> String? {
        server.appendingPathComponent("appcast.xml").absoluteString
    }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem,
                 updateCheck: SPUUpdateCheck) throws {
        guard item.channel == nil, item.versionString == "25", item.fileURL?.absoluteString == archive
        else { throw CocoaError(.fileReadCorruptFile) }
    }

    func updater(_ updater: SPUUpdater, willDownloadUpdate item: SUAppcastItem,
                 with request: NSMutableURLRequest) {
        guard request.url?.absoluteString == archive else { fatalError("Wrong release URL") }
        request.url = server.appendingPathComponent("Kiyi-1.5.4-arm64.zip")
    }
}
