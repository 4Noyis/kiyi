import AppKit
import Sparkle

// Replaces App.swift only in disposable, loopback-only integration builds.
@main
@MainActor
final class UpgradeHost: NSObject, NSApplicationDelegate, SPUUserDriver {
    private var updater: SPUUpdater?
    private var channelDelegate: SPUUpdaterDelegate?
    private let bundle = Bundle.main
    private var folder: URL { bundle.bundleURL.deletingLastPathComponent() }

    static func main() {
        let app = NSApplication.shared
        let host = UpgradeHost()
        app.delegate = host
        withExtendedLifetime(host) { app.run() }
    }

    private func record(_ message: String) {
        let path = folder.appendingPathComponent("events")
        let text = (try? String(contentsOf: path, encoding: .utf8)) ?? ""
        try! (text + message + "\n").write(to: path, atomically: true, encoding: .utf8)
    }

    private func fail(_ message: String) {
        record("ERROR " + message)
        NSApp.terminate(nil)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if SIGNED_UPGRADE
        guard bundle.bundleIdentifier == "local.kiyi.signedprobe",
              let server = URL(string: bundle.object(forInfoDictionaryKey: "TestURL") as? String ?? ""),
              server.absoluteString == "http://127.0.0.1:39071/",
              let selection = bundle.object(forInfoDictionaryKey: "TestPair") as? String,
              let pair = SignedUpgradePair(selection),
              let host = Bundle(url: folder.appendingPathComponent("Kiyi.app")),
              host.bundleIdentifier == "local.kiyi.desktop",
              let info = host.infoDictionary,
              UpdateTrack.verified(info) == .stable,
              let build = info["CFBundleVersion"] as? String,
              let version = info["CFBundleShortVersionString"] as? String else {
            fail("Invalid test bundles")
            return
        }
        record("host " + build)
        if (build, version) == pair.target {
            record("relaunch verified")
            NSApp.terminate(nil)
            return
        }
        guard (build, version) == pair.source else { fail("Wrong build"); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 70) { self.fail("Signed upgrade timed out") }
        let delegate = SignedUpgrade(server: server, pair: pair)
        guard delegate.responds(to: NSSelectorFromString("feedURLStringForUpdater:")),
              delegate.responds(to: NSSelectorFromString("updater:willDownloadUpdate:withRequest:"))
        else { fail("Missing Sparkle delegate selectors"); return }
        #else
        guard let id = bundle.bundleIdentifier, id.hasPrefix("local.kiyi.upgradetest."),
              let info = bundle.infoDictionary, let build = info["CFBundleVersion"] as? String,
              let feed = info["SUFeedURL"] as? String, URL(string: feed)?.host == "127.0.0.1",
              let track = UpdateTrack(rawValue: info["KiyiUpdateTrack"] as? String ?? "stable")
        else { NSApp.terminate(nil); return }
        guard labBuild == build else { fail("Executable did not match build"); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 70) {
            self.fail("Update timed out")
        }
        record("started " + build)
        let defaults = UserDefaults.standard
        if build == "20" {
            guard defaults.string(forKey: "UpgradeSentinel") == id else { fail("Lost settings"); return }
            defaults.removePersistentDomain(forName: id)
            record("relaunch verified")
            NSApp.terminate(nil)
            return
        }
        guard build == "19" else { fail("Wrong build"); return }
        defaults.set(id, forKey: "UpgradeSentinel")
        let delegate = ChannelDelegate(track)
        let host = bundle
        #endif
        channelDelegate = delegate
        let engine = SPUUpdater(hostBundle: host, applicationBundle: bundle,
                                userDriver: self, delegate: delegate)
        updater = engine
        do {
            #if SIGNED_UPGRADE
            guard engine.feedURL == server.appendingPathComponent("appcast.xml") else {
                fail("Unexpected feed URL")
                return
            }
            #endif
            try engine.start()
            engine.checkForUpdates()
        } catch { fail(String(describing: error)) }
    }

    func show(_ request: SPUUpdatePermissionRequest,
                                     reply: @escaping (SUUpdatePermissionResponse) -> Void) { fail("Unexpected permission") }
    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) { record("checking") }
    func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState,
                         reply: @escaping (SPUUserUpdateChoice) -> Void) {
        #if SIGNED_UPGRADE
        let expected = (channelDelegate as? SignedUpgrade)?.accepts(appcastItem) == true
        #else
        let expected = appcastItem.versionString == "20" && appcastItem.fileURL?.host == "127.0.0.1"
        #endif
        guard expected else {
            reply(.dismiss)
            fail("Unexpected update")
            return
        }
        record("found " + (appcastItem.channel ?? "stable"))
        reply(.install)
    }
    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) { fail(String(describing: error)) }
    func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
        acknowledgement()
        fail(String(describing: error))
    }
    func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
        acknowledgement()
        fail(String(describing: error))
    }
    func showDownloadInitiated(cancellation: @escaping () -> Void) { record("download") }
    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {}
    func showDownloadDidReceiveData(ofLength length: UInt64) {}
    func showDownloadDidStartExtractingUpdate() { record("extracting") }
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        record("installing")
        reply(.install)
    }
    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool,
                              retryTerminatingApplication: @escaping () -> Void) {}
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }
    func dismissUpdateInstallation() {}
    func showUpdateInFocus() {}
}
