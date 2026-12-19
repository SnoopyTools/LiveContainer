//
//  LCWallpaper.swift
//  LiveContainer – Enhanced Edition
//
//  Optional Home Screen wallpaper behind the app list / icon grid.
//  The picked photo is resized and stored as a JPEG in Application Support.
//

import SwiftUI
import UIKit
import PhotosUI

final class LCWallpaperStore: NSObject, ObservableObject, PHPickerViewControllerDelegate {
    static let shared = LCWallpaperStore()

    static let dimKey = "LCWallpaperDim"

    @Published private(set) var image: UIImage?

    private var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("LCEnhanced", isDirectory: true)
            .appendingPathComponent("Wallpaper.jpg")
    }

    var hasWallpaper: Bool { image != nil }

    private override init() {
        super.init()
        if let data = try? Data(contentsOf: fileURL) {
            image = UIImage(data: data)
        }
    }

    // MARK: Picking

    func pickPhoto() {
        DispatchQueue.main.async {
            var config = PHPickerConfiguration()
            config.filter = .images
            config.selectionLimit = 1
            let picker = PHPickerViewController(configuration: config)
            picker.delegate = self
            LCAppLauncher.topViewController()?.present(picker, animated: true)
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider,
              provider.canLoadObject(ofClass: UIImage.self) else { return }
        provider.loadObject(ofClass: UIImage.self) { [weak self] object, error in
            guard let self else { return }
            if let image = object as? UIImage {
                self.save(image)
            } else if let error {
                LCAppLauncher.showError(error.localizedDescription)
            }
        }
    }

    // MARK: Storage

    private func save(_ original: UIImage) {
        // Keep the file small: no wider than about two screens' worth of pixels.
        let maxSide: CGFloat = 2800
        let size = original.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            original.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let data = resized.jpegData(compressionQuality: 0.85) else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            DispatchQueue.main.async {
                withAnimation { self.image = resized }
            }
        } catch {
            LCAppLauncher.showError(error.localizedDescription)
        }
    }

    func remove() {
        try? FileManager.default.removeItem(at: fileURL)
        withAnimation { image = nil }
    }
}

/// Full-screen wallpaper layer. Draws nothing when no wallpaper is set.
struct LCWallpaperBackground: View {
    @ObservedObject private var store = LCWallpaperStore.shared
    @AppStorage(LCWallpaperStore.dimKey, store: LCUtils.appGroupUserDefault) private var dim = true

    var body: some View {
        if let image = store.image {
            GeometryReader { geo in
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .overlay(Color.black.opacity(dim ? 0.25 : 0))
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
    }
}

/// Lets tiles switch their labels to white-with-shadow over a wallpaper, like iOS.
private struct LCOnWallpaperKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var lcOnWallpaper: Bool {
        get { self[LCOnWallpaperKey.self] }
        set { self[LCOnWallpaperKey.self] = newValue }
    }
}

/// Menu items for the app list's toolbar menu.
struct LCWallpaperMenu: View {
    @ObservedObject private var store = LCWallpaperStore.shared
    @AppStorage(LCWallpaperStore.dimKey, store: LCUtils.appGroupUserDefault) private var dim = true

    var body: some View {
        Menu {
            Button {
                store.pickPhoto()
            } label: {
                Label(store.hasWallpaper ? "Change Wallpaper…" : "Choose Wallpaper…", systemImage: "photo")
            }
            if store.hasWallpaper {
                Toggle(isOn: $dim) {
                    Label("Dim Wallpaper", systemImage: "circle.lefthalf.filled")
                }
                Button(role: .destructive) {
                    store.remove()
                } label: {
                    Label("Remove Wallpaper", systemImage: "trash")
                }
            }
        } label: {
            Label("Wallpaper", systemImage: "photo.on.rectangle")
        }
    }
}
