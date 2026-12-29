import Foundation
#if canImport(Sparkle)
import Sparkle
#endif

@main
struct UpdateTracks {
    static func main() throws {
        precondition(UpdateTrack.stable.accepts(channel: nil))
        precondition(!UpdateTrack.beta.accepts(channel: nil))
        precondition(UpdateTrack.beta.accepts(channel: "beta"))
        precondition(!UpdateTrack.stable.accepts(channel: "beta"))
        precondition(!UpdateTrack.beta.accepts(channel: "unknown"))
        let key = Data(repeating: 1, count: 32).base64EncodedString()
        var info: [String: Any] = [
            "CFBundleIdentifier": "local.kiyi.desktop",
            "SUFeedURL": UpdateTrack.stable.feed, "SUPublicEDKey": key,
            "SURequireSignedFeed": true, "SURequireFeedBundleIdentifier": true,
            "SUVerifyUpdateBeforeExtraction": true, "SUAllowsPackageUpdates": false,
            "SUSignedFeedFailureExpirationInterval": 0
        ]
        precondition(UpdateTrack.verified(info) == .stable)
        for field in info.keys {
            var missing = info
            missing.removeValue(forKey: field)
            precondition(UpdateTrack.verified(missing) == nil)
        }
        for value in ["", "Preview", "RC2", "beta"] {
            info["KiyiChannel"] = value
            precondition(UpdateTrack.verified(info) == nil)
        }
        info.removeValue(forKey: "KiyiChannel")
        info["KiyiUpdateTrack"] = "beta"
        precondition(UpdateTrack.verified(info) == nil)
        info["SUFeedURL"] = UpdateTrack.beta.feed
        precondition(UpdateTrack.verified(info) == .beta)
        for bad in ["stable", "Beta", "", 1] as [Any] {
            info["KiyiUpdateTrack"] = bad
            precondition(UpdateTrack.verified(info) == nil)
        }
        info.removeValue(forKey: "KiyiUpdateTrack")
        precondition(UpdateTrack.verified(info) == nil)
        info["SUFeedURL"] = UpdateTrack.stable.feed
        info["SUPublicEDKey"] = Data(repeating: 0, count: 32).base64EncodedString()
        precondition(UpdateTrack.verified(info) == nil)
        #if canImport(Sparkle)
        let delegate = ChannelDelegate(.beta)
        precondition(delegate.responds(to: NSSelectorFromString("updater:shouldProceedWithUpdate:updateCheck:error:")))
        precondition(delegate.responds(to: #selector(SPUUpdaterDelegate.allowedChannels(for:))))
        #endif
        if CommandLine.arguments.count == 3 {
            let url = URL(fileURLWithPath: CommandLine.arguments[1])
            let data = try Data(contentsOf: url)
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
            let actual = UpdateTrack.verified(plist as! [String: Any])
            precondition(actual?.rawValue == CommandLine.arguments[2])
        }
        print("OK: offline, stable and beta updater boundaries")
    }
}
