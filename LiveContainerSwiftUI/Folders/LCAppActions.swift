//
//  LCAppActions.swift
//  LiveContainer – Enhanced Edition
//
//  The long-press actions from the upstream app banner (LCAppBannerViewController),
//  shared so Home Screen icons and folder icons offer exactly the same menu.
//

import SwiftUI
import UIKit

// MARK: - Delegate in the environment

private struct LCAppDelegateKey: EnvironmentKey {
    static let defaultValue: LCAppBannerDelegate? = nil
}

extension EnvironmentValues {
    /// The app list, which can install web clips, prompt for icon styles and push settings.
    var lcAppDelegate: LCAppBannerDelegate? {
        get { self[LCAppDelegateKey.self] }
        set { self[LCAppDelegateKey.self] = newValue }
    }
}

// MARK: - Actions

enum LCAppActions {

    static func openDataFolder(_ model: LCAppModel) {
        guard let folderName = model.uiSelectedContainer?.folderName,
              let url = URL(string: "shareddocuments://\(LCPath.dataPath.path)/\(folderName)") else {
            return
        }
        UIApplication.shared.open(url)
    }

    static func copyLaunchUrl(_ model: LCAppModel) {
        guard let relativeBundlePath = model.appInfo.relativeBundlePath else { return }
        if let folderName = model.uiSelectedContainer?.folderName {
            UIPasteboard.general.string = "livecontainer://livecontainer-launch?bundle-name=\(relativeBundlePath)&container-folder-name=\(folderName)"
        } else {
            UIPasteboard.general.string = "livecontainer://livecontainer-launch?bundle-name=\(relativeBundlePath)"
        }
    }

    static func createAppClip(_ model: LCAppModel, delegate: LCAppBannerDelegate?) {
        guard let delegate else { return }
        Task { @MainActor in
            guard let style = await delegate.promptForGeneratedIconStyle() else { return }
            do {
                guard let profile = model.appInfo.generateWebClipConfig(
                    withContainerId: model.uiSelectedContainer?.folderName,
                    iconStyle: style
                ) else {
                    throw CocoaError(.propertyListWriteInvalid)
                }
                let data = try PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
                delegate.installMdm(data: data)
            } catch {
                LCAppLauncher.showError(error.localizedDescription)
            }
        }
    }

    static func saveIcon(_ model: LCAppModel, delegate: LCAppBannerDelegate?) {
        guard let delegate else { return }
        Task { @MainActor in
            guard let style = await delegate.promptForGeneratedIconStyle() else { return }
            LCIconExporter.shared.export(model: model, style: style)
        }
    }
}

/// Saves a generated icon PNG through the Files "Save" sheet, then cleans up the temp copy.
final class LCIconExporter: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    static let shared = LCIconExporter()
    private var temporaryDirectory: URL?

    @MainActor
    func export(model: LCAppModel, style: GeneratedIconStyle) {
        do {
            guard let image = model.appInfo.generateLiveContainerWrappedIcon(with: style),
                  let imageData = image.pngData() else {
                throw CocoaError(.fileWriteUnknown)
            }
            cleanup()
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let rawName = model.appInfo.displayName() ?? model.displayName
            let fileURL = dir.appendingPathComponent("\(rawName.replacingOccurrences(of: "/", with: "_")) Icon.png")
            try imageData.write(to: fileURL, options: .atomic)
            temporaryDirectory = dir

            guard let presenter = LCAppLauncher.topViewController() else {
                cleanup()
                return
            }
            let picker = UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
            picker.delegate = self
            picker.presentationController?.delegate = self
            presenter.present(picker, animated: true)
        } catch {
            cleanup()
            LCAppLauncher.showError(error.localizedDescription)
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { cleanup() }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { cleanup() }
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { cleanup() }

    private func cleanup() {
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        temporaryDirectory = nil
    }
}
