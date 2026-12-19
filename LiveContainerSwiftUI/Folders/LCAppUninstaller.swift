//
//  LCAppUninstaller.swift
//  LiveContainer – Enhanced Edition
//
//  Uninstall path for app tiles (Home grid and folders). Mirrors
//  LCAppBannerViewController.uninstall() so deleting from a folder behaves
//  exactly like deleting from the upstream banner's long-press menu.
//

import UIKit
import SwiftUI

enum LCAppUninstaller {

    /// Shared apps belong to the primary LiveContainer, so upstream hides Uninstall for them.
    static func canUninstall(_ model: LCAppModel) -> Bool {
        !model.uiIsShared
    }

    @MainActor
    private static func ask(title: String, message: String, confirm: String, cancel: String) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            guard let vc = LCAppLauncher.topViewController() else {
                cont.resume(returning: false)
                return
            }
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: cancel, style: .cancel) { _ in cont.resume(returning: false) })
            alert.addAction(UIAlertAction(title: confirm, style: .destructive) { _ in cont.resume(returning: true) })
            vc.present(alert, animated: true)
        }
    }

    static func uninstall(_ model: LCAppModel) {
        Task { @MainActor in
            guard canUninstall(model) else { return }
            let appInfo = model.appInfo
            let displayName = appInfo.displayName() ?? model.displayName
            let containers = appInfo.containers

            // Deleting the bundle of an app that is still running in a window would crash it.
            if containers.contains(where: { MultitaskManager.isUsing(container: $0.folderName) }) {
                LCAppLauncher.showError("\(displayName) is still running. Close it first, then try again.")
                return
            }

            guard await ask(title: "lc.appBanner.confirmUninstallTitle".loc,
                            message: "lc.appBanner.confirmUninstallMsg %@".localizeWithFormat(displayName),
                            confirm: "lc.appBanner.uninstall".loc,
                            cancel: "lc.common.cancel".loc) else { return }

            var removeData = false
            if !containers.isEmpty {
                removeData = await ask(title: "lc.appBanner.deleteDataTitle".loc,
                                       message: "lc.appBanner.deleteDataMsg %@".localizeWithFormat(displayName),
                                       confirm: "lc.common.delete".loc,
                                       cancel: "lc.common.no".loc)
            }

            do {
                guard let bundlePath = appInfo.bundlePath() else {
                    throw CocoaError(.fileNoSuchFile)
                }
                let fileManager = FileManager.default
                try fileManager.removeItem(atPath: bundlePath)

                // Same as LCAppListView.removeApp(app:). The folder store prunes the
                // stale identifier automatically when the app list changes.
                let shared = DataManager.shared.model
                withAnimation {
                    shared.apps.removeAll { $0 == model }
                    shared.hiddenApps.removeAll { $0 == model }
                }

                if removeData {
                    for container in containers {
                        let dataUUID = container.folderName
                        try fileManager.removeItem(at: LCPath.dataPath.appendingPathComponent(dataUUID))
                        LCUtils.removeAppKeychain(dataUUID: dataUUID)
                        shared.appDataFolderNames.removeAll { $0 == dataUUID }
                    }
                }
            } catch {
                LCAppLauncher.showError(error.localizedDescription)
            }
        }
    }
}
