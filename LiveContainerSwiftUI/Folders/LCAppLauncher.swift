//
//  LCAppLauncher.swift
//  LiveContainer – Enhanced Edition
//
//  Shared launch path for app tiles shown in folders / icon grid.
//  Mirrors LCAppBannerViewController.runButtonTapped() so that launching from a
//  folder behaves exactly like launching from the upstream banner.
//

import UIKit
import SwiftUI

enum LCAppLauncher {

    static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ??
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var vc = scene?.keyWindow?.rootViewController
        while let presented = vc?.presentedViewController, !presented.isBeingDismissed {
            vc = presented
        }
        return vc
    }

    static func showError(_ message: String) {
        DispatchQueue.main.async {
            let alert = UIAlertController(title: "lc.common.error".loc, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "lc.common.ok".loc, style: .cancel))
            alert.addAction(UIAlertAction(title: "lc.common.copy".loc, style: .default) { _ in
                UIPasteboard.general.string = message
            })
            topViewController()?.present(alert, animated: true)
        }
    }

    /// Returns true if an already-running multitask window for this app was brought to front.
    @MainActor
    static func bringToFrontIfRunning(_ model: LCAppModel) -> Bool {
        guard #available(iOS 16.0, *),
              let folder = model.uiSelectedContainer?.folderName,
              MultitaskManager.isUsing(container: folder) else { return false }
        if #available(iOS 16.1, *), MultitaskWindowManager.openExistingAppWindow(dataUUID: folder) {
            return true
        }
        return LCAppSwitchManager.shared.switchTo(dataUUID: folder)
    }

    static func launch(_ model: LCAppModel, multitask: Bool? = nil) {
        Task { @MainActor in
            if multitask == nil, bringToFrontIfRunning(model) { return }
            if model.appInfo.isLocked && !DataManager.shared.model.isHiddenAppUnlocked {
                do {
                    if !(try await LCUtils.authenticateUser()) { return }
                } catch {
                    showError(error.localizedDescription)
                    return
                }
            }
            do {
                // nil lets LCAppModel apply the per-app override (Automatic / Standard /
                // Multitasking) and the global default, exactly as upstream does.
                try await model.runApp(multitask: multitask)
            } catch {
                showError(error.localizedDescription)
            }
        }
    }
}
