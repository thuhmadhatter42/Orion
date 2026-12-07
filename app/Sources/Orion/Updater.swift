import Combine
import Foundation
import Sparkle
import SwiftUI

/// Beat Key › Check for Updates… and the check Run Doctor ends with. Sparkle's standard UI
/// (SPUStandardUpdaterController); feed, key and the daily automatic check are in Info.plist
/// (SUFeedURL, SUPublicEDKey, SUEnableAutomaticChecks, SUScheduledCheckInterval).
final class AppUpdater: ObservableObject {
    @Published private(set) var canCheck = false
    private let controller: SPUStandardUpdaterController?
    /// Sparkle's outcomes into beatkey.log (the updater keeps a weak reference; this holds it).
    private let log = UpdaterLog()

    /// No updater when the process is not a bundled app that carries a feed (`swift run`, tests):
    /// Sparkle would only show an error there.
    init(bundle: Bundle = .main) {
        guard AppUpdater.isUpdatable(bundle: bundle) else { controller = nil; return }
        let c = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: log, userDriverDelegate: nil)
        controller = c
        c.updater.publisher(for: \.canCheckForUpdates).receive(on: DispatchQueue.main).assign(to: &$canCheck)
    }

    static func isUpdatable(bundle: Bundle) -> Bool {
        bundle.bundleURL.pathExtension == "app" && bundle.object(forInfoDictionaryKey: "SUFeedURL") is String
    }

    private var checkedAtLaunch = false

    /// Once per launch: Sparkle's silent check (Sparkle's own scheduled check waits out its 24 h
    /// interval, so a Beat Key opened an hour after the last check would not look). Shows a window
    /// only when a newer Beat Key exists; "up to date" and errors stay silent. Same updater as the menu item.
    func checkInBackgroundAtLaunch() {
        guard !checkedAtLaunch else { return }
        checkedAtLaunch = true
        guard let c = controller else {
            AppLog.log("update check: no updater (not a bundled app with a feed); launch check skipped")
            return
        }
        AppLog.log("update check: launch check (Sparkle, in the background)")
        c.updater.checkForUpdatesInBackground()
    }

    /// A user-initiated check: Sparkle shows "up to date", the update offer, or the error.
    func checkForUpdates() {
        DispatchQueue.main.async {
            guard let c = self.controller else {
                AppLog.log("update check: not run (no updater: not a bundled app with a feed)")
                return
            }
            guard c.updater.canCheckForUpdates else {
                AppLog.log("update check: not run (Sparkle cannot check now: a check or an update is already in progress)")
                return
            }
            AppLog.log("update check: asked by the user")
            c.checkForUpdates(nil)
        }
    }
}

/// Sparkle's outcomes, one beatkey.log line each: found / not found, a failed download, an abort (a failed check,
/// a bad signature, a failed install) and the end of every cycle with its error.
final class UpdaterLog: NSObject, SPUUpdaterDelegate {
    private static func describe(_ e: Error) -> String {
        let n = e as NSError
        return "\(n.localizedDescription) (\(n.domain) \(n.code))"
    }

    /// Sparkle reports "no update" and "the user canceled the password prompt" as errors; they are outcomes.
    private static func benign(_ e: Error) -> String? {
        let n = e as NSError
        guard n.domain == SUSparkleErrorDomain else { return nil }
        switch n.code {
        case Int(SUError.noUpdateError.rawValue): return "up to date"
        case Int(SUError.installationCanceledError.rawValue): return "install canceled by the user"
        default: return nil
        }
    }

    private static func kind(_ c: SPUUpdateCheck) -> String {
        switch c {
        case .updates: return "update check (user)"
        case .updatesInBackground: return "update check (background)"
        case .updateInformation: return "update check (information)"
        @unknown default: return "update check (kind \(c.rawValue))"
        }
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        AppLog.log("update check: found Beat Key \(item.displayVersionString) (build \(item.versionString))")
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        AppLog.log("update check: no update (\(UpdaterLog.describe(error)))")
    }

    func updater(_ updater: SPUUpdater, failedToDownloadUpdate item: SUAppcastItem, error: Error) {
        AppLog.shared.error("Updater", "update download of \(item.displayVersionString) failed: \(UpdaterLog.describe(error))")
    }

    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        AppLog.log("update: installing Beat Key \(item.displayVersionString)")
    }

    /// The one ERROR line for a failed check, a bad signature or a failed install.
    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        if let b = UpdaterLog.benign(error) { AppLog.log("update check: \(b)"); return }
        AppLog.shared.error("Updater", "update aborted: \(UpdaterLog.describe(error))")
    }

    /// The end of every cycle (its error, if any, was already logged by didAbortWithError).
    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        let how = error.map { UpdaterLog.benign($0) ?? "stopped: \(UpdaterLog.describe($0))" } ?? "ok"
        AppLog.log("\(UpdaterLog.kind(updateCheck)) finished (\(how))")
    }
}

/// The menu item; its own view so the disabled state follows the updater.
struct CheckForUpdatesButton: View {
    @ObservedObject var updater: AppUpdater
    var body: some View {
        Button(Brand.checkForUpdates) { updater.checkForUpdates() }
            .disabled(!updater.canCheck)
    }
}
