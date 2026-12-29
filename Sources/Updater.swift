import Foundation
#if canImport(Sparkle)
import Sparkle
#endif

enum UpdateTrack: String {
    case stable, beta

    var feed: String {
        let releases = "https://github.com/4Noyis/kiyi/releases/"
        switch self {
        case .stable: return releases + "latest/download/appcast.xml"
        case .beta: return releases + "download/beta/appcast-beta.xml"
        }
    }

    func accepts(channel: String?) -> Bool {
        switch self {
        case .stable: return channel == nil
        case .beta: return channel == "beta"
        }
    }

    static func verified(_ info: [String: Any]) -> UpdateTrack? {
        guard info["KiyiChannel"] == nil,
              info["CFBundleIdentifier"] as? String == "local.kiyi.desktop",
              info["SUVerifyUpdateBeforeExtraction"] as? Bool == true,
              info["SURequireSignedFeed"] as? Bool == true,
              info["SURequireFeedBundleIdentifier"] as? Bool == true,
              info["SUAllowsPackageUpdates"] as? Bool == false,
              info["SUSignedFeedFailureExpirationInterval"] as? Int == 0,
              let key = info["SUPublicEDKey"] as? String,
              let data = Data(base64Encoded: key), data.count == 32,
              data.contains(where: { $0 != 0 }) else { return nil }
        let track: UpdateTrack
        if let marker = info["KiyiUpdateTrack"] {
            guard marker as? String == "beta" else { return nil }
            track = .beta
        } else {
            track = .stable
        }
        return info["SUFeedURL"] as? String == track.feed ? track : nil
    }
}

#if canImport(Sparkle)
final class ChannelDelegate: NSObject, SPUUpdaterDelegate {
    private let track: UpdateTrack

    init(_ track: UpdateTrack) { self.track = track }

    func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        track == .beta ? ["beta"] : []
    }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem,
                 updateCheck: SPUUpdateCheck) throws {
        // Sparkle includes untagged items even when beta is explicitly allowed.
        guard track.accepts(channel: item.channel) else {
            throw NSError(domain: "local.kiyi.updates", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Unexpected update channel."])
        }
    }
}
#endif

@MainActor
final class KiyiUpdater {
    #if canImport(Sparkle)
    private var controller: SPUStandardUpdaterController?
    private var delegate: ChannelDelegate?
    #endif

    func start() {
        #if canImport(Sparkle)
        guard controller == nil, let info = Bundle.main.infoDictionary,
              let track = UpdateTrack.verified(info) else { return }

        delegate = ChannelDelegate(track)
        // Leave automatic checks unset so that Sparkle asks for consent.
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: delegate,
            userDriverDelegate: nil
        )
        #endif
    }
}
