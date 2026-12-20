//
//  LCFolderViews.swift
//  LiveContainer – Enhanced Edition
//
//  Native-looking folder icons, app tiles, the folder overlay and the
//  drag-and-drop icon grid used by the "Icons" layout and "Edit Layout".
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Shared helpers

enum LCFolderPrompt {
    /// UIKit text prompt – reliable inside sheets, overlays and UIKit-hosted banners.
    static func askName(title: String, message: String? = nil, initial: String = "", confirm: String = "lc.common.ok".loc, completion: @escaping (String) -> Void) {
        DispatchQueue.main.async {
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            alert.addTextField { tf in
                tf.text = initial
                tf.placeholder = "Folder name"
                tf.clearButtonMode = .whileEditing
                tf.autocapitalizationType = .words
            }
            alert.addAction(UIAlertAction(title: "lc.common.cancel".loc, style: .cancel))
            alert.addAction(UIAlertAction(title: confirm, style: .default) { _ in
                let text = alert.textFields?.first?.text ?? ""
                if !text.trimmingCharacters(in: .whitespaces).isEmpty { completion(text) }
            })
            LCAppLauncher.topViewController()?.present(alert, animated: true)
        }
    }

    static func confirmDelete(folder: LCAppFolder, completion: @escaping () -> Void) {
        DispatchQueue.main.async {
            let alert = UIAlertController(
                title: "Delete \u{201C}\(folder.name)\u{201D}?",
                message: "The apps in this folder will move back to the app list. No apps or data will be removed.",
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "lc.common.cancel".loc, style: .cancel))
            alert.addAction(UIAlertAction(title: "Delete Folder", style: .destructive) { _ in completion() })
            LCAppLauncher.topViewController()?.present(alert, animated: true)
        }
    }
}

/// Menus shared by SwiftUI tiles and the UIKit banner.
enum LCFolderMenus {
    /// UIKit "Move to Folder" / "Remove from Folder" elements for an app banner.
    static func uiMenuElements(for model: LCAppModel) -> [UIMenuElement] {
        // Hidden apps never participate in folders.
        guard !model.appInfo.isHidden, let appId = LCFolderStore.identifier(for: model) else { return [] }
        let store = LCFolderStore.shared
        let current = store.folder(containing: appId)
        var moveChildren: [UIMenuElement] = store.folders.filter { $0.id != current?.id }.map { folder in
            UIAction(title: folder.name, image: UIImage(systemName: "folder")) { _ in
                withAnimation { store.move(appId: appId, toFolder: folder.id) }
            }
        }
        moveChildren.append(UIAction(title: "New Folder…", image: UIImage(systemName: "folder.badge.plus")) { _ in
            LCFolderPrompt.askName(title: "New Folder", initial: LCFolderStore.suggestedName(for: [model]), confirm: "Create") { name in
                withAnimation { store.createFolder(named: name, with: [appId]) }
            }
        })
        var elements: [UIMenuElement] = [
            UIMenu(title: "Move to Folder", image: UIImage(systemName: "folder"), children: moveChildren)
        ]
        if let current {
            elements.append(UIAction(title: "Remove from \u{201C}\(current.name)\u{201D}", image: UIImage(systemName: "folder.badge.minus")) { _ in
                withAnimation { store.removeFromFolder(appId: appId) }
            })
        }
        return elements
    }
}

// MARK: - Icons

struct LCAppIconImage: View {
    @ObservedObject var model: LCAppModel
    var size: CGFloat
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false

    var body: some View {
        Image(uiImage: model.appInfo.iconIsDarkIcon(darkModeIcon))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct LCFolderIconView: View {
    let folder: LCAppFolder
    let apps: [LCAppModel]
    var size: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let inner = size * 0.12
        let cell = (size - inner * 2 - inner * 0.5 * 2) / 3
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.04))
                )
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell), spacing: inner * 0.5), count: 3), spacing: inner * 0.5) {
                ForEach(Array(apps.prefix(9)), id: \.self) { app in
                    LCAppIconImage(model: app, size: cell)
                }
                ForEach(0..<max(0, 9 - min(9, apps.count)), id: \.self) { _ in
                    Color.clear.frame(width: cell, height: cell)
                }
            }
            .padding(inner)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.3 : 0.08), radius: 2, y: 1)
    }
}

// MARK: - Tiles

struct LCAppTile: View {
    @ObservedObject var model: LCAppModel
    var iconSize: CGFloat
    var editing: Bool
    var onSettings: (LCAppModel) -> Void
    var onEditLayout: () -> Void
    @ObservedObject private var store = LCFolderStore.shared
    @State private var wiggle = false
    @Environment(\.lcOnWallpaper) private var onWallpaper
    @Environment(\.lcAppDelegate) private var appDelegate

    var body: some View {
        VStack(spacing: 6) {
            LCAppIconImage(model: model, size: iconSize)
                .overlay(alignment: .bottomTrailing) {
                    if isRunning {
                        Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                            .overlay(Circle().stroke(Color(UIColor.systemBackground), lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                            .accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .topLeading) {
                    // Enhanced Edition: iOS-style delete badge while icons wiggle.
                    if editing && LCAppUninstaller.canUninstall(model) {
                        Button {
                            LCAppUninstaller.uninstall(model)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color(UIColor.systemGray))
                                .font(.system(size: 20))
                        }
                        .offset(x: -8, y: -8)
                        .accessibilityLabel("Delete \(model.appInfo.displayName() ?? "app")")
                    }
                }
                .rotationEffect(.degrees(editing ? (wiggle ? 1.5 : -1.5) : 0))
                .animation(editing ? .easeInOut(duration: 0.13).repeatForever(autoreverses: true) : .default, value: wiggle)
                .onAppear { wiggle = editing }
                .onChange(of: editing) { wiggle = $0 }
            Text(model.appInfo.displayName())
                .font(LCHomeMetrics.labelFont)
                .lineLimit(1)
                .frame(width: iconSize + 20)
                .modifier(LCTileLabelStyle(onWallpaper: onWallpaper))
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !editing else { return }
            LCAppLauncher.launch(model)
        }
        .modifier(LCContextMenuIf(enabled: !editing) { menu })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.appInfo.displayName())
        .accessibilityHint(isRunning ? "Running. Double tap to switch to it." : "Double tap to open.")
        .accessibilityAddTraits(.isButton)
    }

    private var isRunning: Bool {
        guard let folder = model.uiSelectedContainer?.folderName else { return false }
        return MultitaskManager.isUsing(container: folder)
    }

    /// Same menu, in the same order, as the upstream app banner (LCAppBannerViewController.makeContextMenu),
    /// plus Move to Folder from the Enhanced Edition and Edit Home Screen.
    @ViewBuilder private var menu: some View {
        if model.uiContainers.count > 1 {
            Section("Containers") {
                ForEach(model.uiContainers, id: \.self) { container in
                    Button {
                        model.uiSelectedContainer = container
                    } label: {
                        if container == model.uiSelectedContainer {
                            Label(container.name, systemImage: "checkmark")
                        } else {
                            Text(container.name)
                        }
                    }
                }
            }
        }
        Section(model.appInfo.relativeBundlePath ?? "") {
            if !model.uiIsShared, model.uiSelectedContainer != nil {
                Button { LCAppActions.openDataFolder(model) } label: {
                    Label("lc.appBanner.openDataFolder".loc, systemImage: "folder")
                }
            }
            if #available(iOS 16.0, *) {
                let mt = model.shouldLaunchInMultitaskMode
                Button { LCAppLauncher.launch(model, multitask: !mt) } label: {
                    Label(mt ? "lc.appBanner.run".loc : "lc.appBanner.multitask".loc,
                          systemImage: mt ? "play.fill" : "macwindow.badge.plus")
                }
            }
            Menu {
                Button { LCAppActions.copyLaunchUrl(model) } label: {
                    Label("lc.appBanner.copyLaunchUrl".loc, systemImage: "link")
                }
                Button { LCAppActions.saveIcon(model, delegate: appDelegate) } label: {
                    Label("lc.appBanner.saveAppIcon".loc, systemImage: "square.and.arrow.down")
                }
                Button { LCAppActions.createAppClip(model, delegate: appDelegate) } label: {
                    Label("lc.appBanner.createAppClip".loc, systemImage: "appclip")
                }
            } label: {
                Label("lc.appBanner.addToHomeScreen".loc, systemImage: "plus.app")
            }
            if let appId = LCFolderStore.identifier(for: model), !model.appInfo.isHidden {
                let current = store.folder(containing: appId)
                Menu {
                    ForEach(store.folders.filter { $0.id != current?.id }) { folder in
                        Button(folder.name) { withAnimation { store.move(appId: appId, toFolder: folder.id) } }
                    }
                    Button {
                        LCFolderPrompt.askName(title: "New Folder", initial: LCFolderStore.suggestedName(for: [model]), confirm: "Create") { name in
                            withAnimation { store.createFolder(named: name, with: [appId]) }
                        }
                    } label: { Label("New Folder…", systemImage: "folder.badge.plus") }
                    if let current {
                        Button { withAnimation { store.removeFromFolder(appId: appId) } } label: {
                            Label("Remove from \u{201C}\(current.name)\u{201D}", systemImage: "folder.badge.minus")
                        }
                    }
                } label: { Label("Move to Folder", systemImage: "folder") }
            }
            Button { onSettings(model) } label: { Label("lc.tabView.settings".loc, systemImage: "gear") }
            if LCAppUninstaller.canUninstall(model) {
                Button(role: .destructive) { LCAppUninstaller.uninstall(model) } label: {
                    Label("lc.appBanner.uninstall".loc, systemImage: "trash")
                }
            }
        }
        Button { onEditLayout() } label: { Label("Edit Home Screen", systemImage: "apps.iphone") }
    }
}

/// Labels under icons: normal text colour, or white with a soft shadow over a wallpaper.
struct LCTileLabelStyle: ViewModifier {
    var onWallpaper: Bool
    func body(content: Content) -> some View {
        if onWallpaper {
            content
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
        } else {
            content.foregroundStyle(.primary)
        }
    }
}

struct LCFolderTile: View {
    let folder: LCAppFolder
    let apps: [LCAppModel]
    var iconSize: CGFloat
    var editing: Bool
    var onOpen: () -> Void
    var onEditLayout: () -> Void
    @ObservedObject private var store = LCFolderStore.shared
    @Environment(\.lcOnWallpaper) private var onWallpaper

    var body: some View {
        VStack(spacing: 6) {
            LCFolderIconView(folder: folder, apps: apps, size: iconSize)
                .modifier(LCWiggle(active: editing))
                .overlay(alignment: .topLeading) {
                    if editing {
                        Button {
                            LCFolderPrompt.confirmDelete(folder: folder) { withAnimation { store.deleteFolder(id: folder.id) } }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color(UIColor.systemGray))
                                .font(.system(size: 20))
                        }
                        .offset(x: -8, y: -8)
                        .accessibilityLabel("Delete folder \(folder.name)")
                    }
                }
            Text(folder.name)
                .font(LCHomeMetrics.labelFont)
                .lineLimit(1)
                .frame(width: iconSize + 20)
                .modifier(LCTileLabelStyle(onWallpaper: onWallpaper))
        }
        .contentShape(Rectangle())
        .onTapGesture { onOpen() }
        .modifier(LCContextMenuIf(enabled: !editing) {
            Button { onOpen() } label: { Label("Open Folder", systemImage: "folder") }
            Button {
                LCFolderPrompt.askName(title: "Rename Folder", initial: folder.name, confirm: "Rename") { store.rename(folderId: folder.id, to: $0) }
            } label: { Label("Rename Folder", systemImage: "pencil") }
            Button { onEditLayout() } label: { Label("Edit Home Screen", systemImage: "apps.iphone") }
            Button(role: .destructive) {
                LCFolderPrompt.confirmDelete(folder: folder) { withAnimation { store.deleteFolder(id: folder.id) } }
            } label: { Label("Delete Folder", systemImage: "trash") }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Folder \(folder.name), \(apps.count) apps")
        .accessibilityAddTraits(.isButton)
    }
}

/// Row used for folders in the upstream (List) layout, sized like an app banner.
struct LCFolderRow: View {
    let folder: LCAppFolder
    let apps: [LCAppModel]
    var onOpen: () -> Void
    var onEditLayout: () -> Void
    @ObservedObject private var store = LCFolderStore.shared

    var body: some View {
        HStack(spacing: 12) {
            LCFolderIconView(folder: folder, apps: apps, size: 60)
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name).font(.system(size: 16, weight: .bold)).lineLimit(1)
                Text(apps.count == 1 ? "1 app" : "\(apps.count) apps")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 15)
        .frame(height: 88)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(UIColor.secondarySystemBackground)))
        .contentShape(Rectangle())
        .onTapGesture { onOpen() }
        .contextMenu {
            Button { onOpen() } label: { Label("Open Folder", systemImage: "folder") }
            Button {
                LCFolderPrompt.askName(title: "Rename Folder", initial: folder.name, confirm: "Rename") { store.rename(folderId: folder.id, to: $0) }
            } label: { Label("Rename Folder", systemImage: "pencil") }
            Button { onEditLayout() } label: { Label("Edit Layout", systemImage: "square.grid.3x3") }
            Button(role: .destructive) {
                LCFolderPrompt.confirmDelete(folder: folder) { withAnimation { store.deleteFolder(id: folder.id) } }
            } label: { Label("Delete Folder", systemImage: "trash") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Folder \(folder.name), \(apps.count) apps")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Drag & drop

enum LCDragPayload {
    static let appPrefix = "lcapp:"
    static let folderPrefix = "lcfolder:"

    static func provider(app id: String) -> NSItemProvider { NSItemProvider(object: (appPrefix + id) as NSString) }
    static func provider(folder id: UUID) -> NSItemProvider { NSItemProvider(object: (folderPrefix + id.uuidString) as NSString) }

    static func load(_ info: DropInfo, _ completion: @escaping (String) -> Void) {
        guard let provider = info.itemProviders(for: [UTType.plainText]).first else { return }
        _ = provider.loadObject(ofClass: NSString.self) { obj, _ in
            if let s = obj as? String { DispatchQueue.main.async { completion(s) } }
        }
    }
}

/// Main-screen grid entry.
enum LCGridEntry: Identifiable, Hashable {
    case folder(LCAppFolder)
    case app(LCAppModel, String)

    var id: String {
        switch self {
        case .folder(let f): return "f-" + f.id.uuidString
        case .app(_, let appId): return "a-" + appId
        }
    }
}

/// Handles drops onto a main-screen tile. Centre of an app = make folder; centre of a
/// folder = add to folder; edges = reorder.
struct LCGridDropDelegate: DropDelegate {
    let target: LCGridEntry
    let tileSize: CGSize
    let rootAppIdsInOrder: () -> [String]
    let onCommitRootOrder: ([String]) -> Void
    let appLookup: (String) -> LCAppModel?
    @Binding var hovered: String?

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [UTType.plainText]) }
    func dropEntered(info: DropInfo) { hovered = target.id }
    func dropExited(info: DropInfo) { if hovered == target.id { hovered = nil } }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    private func isCentre(_ p: CGPoint) -> Bool {
        let insetX = tileSize.width * 0.22, insetY = tileSize.height * 0.18
        return CGRect(origin: .zero, size: tileSize).insetBy(dx: insetX, dy: insetY).contains(p)
    }

    func performDrop(info: DropInfo) -> Bool {
        let centre = isCentre(info.location)
        let after = info.location.x > tileSize.width / 2
        hovered = nil
        LCDragPayload.load(info) { payload in
            let store = LCFolderStore.shared
            if payload.hasPrefix(LCDragPayload.appPrefix) {
                let dragged = String(payload.dropFirst(LCDragPayload.appPrefix.count))
                switch target {
                case .folder(let folder):
                    withAnimation(.spring()) { store.move(appId: dragged, toFolder: folder.id) }
                case .app(let app, let targetId):
                    guard dragged != targetId else { return }
                    if centre {
                        let names = [app] + [appLookup(dragged)].compactMap { $0 }
                        withAnimation(.spring()) {
                            store.makeFolder(dropping: dragged, onto: targetId, suggestedName: LCFolderStore.suggestedName(for: names))
                        }
                    } else {
                        // Reorder on the main screen (also pulls the app out of any folder).
                        var order = rootAppIdsInOrder().filter { $0 != dragged }
                        let idx = (order.firstIndex(of: targetId) ?? order.count) + (after ? 1 : 0)
                        order.insert(dragged, at: min(idx, order.count))
                        withAnimation(.spring()) {
                            store.removeFromFolder(appId: dragged)
                            onCommitRootOrder(order)
                        }
                    }
                }
            } else if payload.hasPrefix(LCDragPayload.folderPrefix),
                      let draggedFolder = UUID(uuidString: String(payload.dropFirst(LCDragPayload.folderPrefix.count))),
                      case .folder(let targetFolder) = target, draggedFolder != targetFolder.id {
                var ids = store.folders.map(\.id).filter { $0 != draggedFolder }
                let idx = (ids.firstIndex(of: targetFolder.id) ?? ids.count) + (after ? 1 : 0)
                ids.insert(draggedFolder, at: min(idx, ids.count))
                withAnimation(.spring()) { store.reorderFolders(ids: ids) }
            }
        }
        return true
    }
}

/// Drop zone for the main grid background: drops an app out of its folder.
struct LCRootDropDelegate: DropDelegate {
    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [UTType.plainText]) }
    func performDrop(info: DropInfo) -> Bool {
        LCDragPayload.load(info) { payload in
            guard payload.hasPrefix(LCDragPayload.appPrefix) else { return }
            let id = String(payload.dropFirst(LCDragPayload.appPrefix.count))
            withAnimation(.spring()) { LCFolderStore.shared.removeFromFolder(appId: id) }
        }
        return true
    }
}

// MARK: - Icon grid (Icons layout + Edit Layout)

struct LCAppGridView: View {
    let apps: [LCAppModel]          // visible, sorted, already filtered by search
    let isSearching: Bool
    var editing: Bool
    var onSettings: (LCAppModel) -> Void
    var onEditLayout: () -> Void
    @Binding var openFolderId: UUID?

    @ObservedObject private var store = LCFolderStore.shared
    @State private var hovered: String?
    @Environment(\.horizontalSizeClass) private var hSize

    private var iconSize: CGFloat { hSize == .regular ? 72 : 60 }
    private var tileSize: CGSize { CGSize(width: iconSize + 16, height: iconSize + 26) }

    private var appsById: [String: LCAppModel] {
        var d: [String: LCAppModel] = [:]
        for a in apps { if let id = LCFolderStore.identifier(for: a) { d[id] = a } }
        return d
    }

    var entries: [LCGridEntry] {
        LCFolderLayoutResolver.entries(apps: apps, folders: store.folders, isSearching: isSearching)
    }

    var body: some View {
        let byId = appsById
        // Enhanced Edition: fixed columns like the iOS Home Screen (4 on iPhone, 6 on iPad).
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: hSize == .regular ? 6 : 4), spacing: 22) {
            ForEach(entries) { entry in
                tile(for: entry, byId: byId)
                    .scaleEffect(hovered == entry.id ? 1.12 : 1)
                    .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hovered)
                    .onDrop(of: [UTType.plainText], delegate: LCGridDropDelegate(
                        target: entry, tileSize: tileSize,
                        rootAppIdsInOrder: { rootOrder(byId: byId) },
                        onCommitRootOrder: commitRootOrder,
                        appLookup: { byId[$0] },
                        hovered: $hovered))
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .onDrop(of: [UTType.plainText], delegate: LCRootDropDelegate())
    }

    @ViewBuilder
    private func tile(for entry: LCGridEntry, byId: [String: LCAppModel]) -> some View {
        switch entry {
        case .folder(let folder):
            let members = store.visibleApps(in: folder, from: apps)
            LCFolderTile(folder: folder, apps: members, iconSize: iconSize, editing: editing,
                         onOpen: { withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { openFolderId = folder.id } },
                         onEditLayout: onEditLayout)
                .onDrag { LCDragPayload.provider(folder: folder.id) }
        case .app(let model, let appId):
            LCAppTile(model: model, iconSize: iconSize, editing: editing, onSettings: onSettings, onEditLayout: onEditLayout)
                .onDrag { LCDragPayload.provider(app: appId) }
        }
    }

    private func rootOrder(byId: [String: LCAppModel]) -> [String] {
        entries.compactMap { entry -> String? in
            if case .app(_, let id) = entry { return id }
            return nil
        }
    }

    /// Main-screen order reuses upstream's custom sort order so it persists with
    /// the existing "Custom" sort option.
    private func commitRootOrder(_ ids: [String]) {
        let mgr = LCAppSortManager.shared
        var full = ids
        // keep any apps not currently shown (e.g. filtered or foldered) after the visible ones
        full += mgr.customSortOrder.filter { !ids.contains($0) }
        mgr.customSortOrder = full
        if mgr.appSortType != .custom { mgr.appSortType = .custom }
    }
}

enum LCFolderLayoutResolver {
    /// Folders first (user order), then apps that are not in a folder (current sort order).
    /// While searching, folders whose name matches are shown, and apps are shown flat.
    static func entries(apps: [LCAppModel], folders: [LCAppFolder], isSearching: Bool) -> [LCGridEntry] {
        let foldered = Set(folders.flatMap(\.appIds))
        var result: [LCGridEntry] = []
        if !isSearching {
            // Empty folders are still shown so the user can manage them.
            result += folders.map { LCGridEntry.folder($0) }
        }
        for app in apps {
            guard let id = LCFolderStore.identifier(for: app) else { continue }
            if isSearching || !foldered.contains(id) {
                result.append(.app(app, id))
            }
        }
        return result
    }
}

// MARK: - Folder overlay

struct LCFolderOverlay: View {
    let folderId: UUID
    let allVisibleApps: [LCAppModel]
    var onSettings: (LCAppModel) -> Void
    var onClose: () -> Void

    @ObservedObject private var store = LCFolderStore.shared
    @State private var editing = false
    @State private var hovered: String?
    @State private var appeared = false
    @Environment(\.horizontalSizeClass) private var hSize

    private var iconSize: CGFloat { hSize == .regular ? 72 : 60 }

    var body: some View {
        if let folder = store.folder(id: folderId) {
            let members = store.visibleApps(in: folder, from: allVisibleApps)
            ZStack {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                    .onDrop(of: [UTType.plainText], delegate: LCRootDropDelegate()) // drag out of folder
                    .accessibilityLabel("Close folder")
                    .accessibilityAddTraits(.isButton)

                VStack(spacing: 18) {
                    Button {
                        LCFolderPrompt.askName(title: "Rename Folder", initial: folder.name, confirm: "Rename") { store.rename(folderId: folder.id, to: $0) }
                    } label: {
                        Text(folder.name)
                            .font(.system(size: 30, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .accessibilityHint("Double tap to rename")

                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: iconSize + 16), spacing: 16)], spacing: 20) {
                            ForEach(members, id: \.self) { app in
                                if let appId = LCFolderStore.identifier(for: app) {
                                    LCAppTile(model: app, iconSize: iconSize, editing: editing,
                                              onSettings: { m in onClose(); onSettings(m) },
                                              onEditLayout: { editing.toggle() })
                                        .scaleEffect(hovered == appId ? 1.12 : 1)
                                        .onDrag { LCDragPayload.provider(app: appId) }
                                        .onDrop(of: [UTType.plainText], delegate: LCFolderReorderDelegate(folderId: folder.id, targetId: appId, members: members.compactMap { LCFolderStore.identifier(for: $0) }, hovered: $hovered))
                                }
                            }
                        }
                        .padding(22)
                    }
                    .frame(maxHeight: 420)
                    .background(
                        RoundedRectangle(cornerRadius: 38, style: .continuous)
                            .fill(.regularMaterial)
                            .shadow(color: .black.opacity(0.18), radius: 24, y: 8)
                    )
                    .frame(maxWidth: 420)

                    if members.isEmpty {
                        Text("This folder is empty. Drag apps here from Edit Layout, or use \u{201C}Move to Folder\u{201D}.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }

                    HStack(spacing: 24) {
                        Button(editing ? "Done" : "Edit") { withAnimation { editing.toggle() } }
                        Button("Delete Folder", role: .destructive) {
                            LCFolderPrompt.confirmDelete(folder: folder) { close(); store.deleteFolder(id: folder.id) }
                        }
                    }
                    .font(.callout.weight(.medium))
                    if editing {
                        Text("Tap \u{2296} to delete an app. Drag to reorder, or drag outside the folder to take it out.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 24)
                .scaleEffect(appeared ? 1 : 0.4)
                .opacity(appeared ? 1 : 0)
            }
            .onAppear { withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { appeared = true } }
            .accessibilityAddTraits(.isModal)
        } else {
            Color.clear.onAppear { onClose() }
        }
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.18)) { appeared = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { onClose() }
    }
}

struct LCFolderReorderDelegate: DropDelegate {
    let folderId: UUID
    let targetId: String
    let members: [String]
    @Binding var hovered: String?

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [UTType.plainText]) }
    func dropEntered(info: DropInfo) { hovered = targetId }
    func dropExited(info: DropInfo) { if hovered == targetId { hovered = nil } }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        hovered = nil
        LCDragPayload.load(info) { payload in
            guard payload.hasPrefix(LCDragPayload.appPrefix) else { return }
            let dragged = String(payload.dropFirst(LCDragPayload.appPrefix.count))
            let store = LCFolderStore.shared
            if members.contains(dragged) {
                var order = members.filter { $0 != dragged }
                let idx = order.firstIndex(of: targetId) ?? order.count
                order.insert(dragged, at: idx)
                withAnimation(.spring()) { store.reorderApps(inFolder: folderId, appIds: order) }
            } else {
                let idx = members.firstIndex(of: targetId)
                withAnimation(.spring()) { store.move(appId: dragged, toFolder: folderId, at: idx) }
            }
        }
        return true
    }
}

// MARK: - Edit Layout sheet

struct LCEditLayoutView: View {
    let apps: [LCAppModel]
    var onSettings: (LCAppModel) -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = LCFolderStore.shared
    @State private var openFolderId: UUID?

    var body: some View {
        NavigationView {
            ZStack {
                ScrollView {
                    Text("Drag an app onto another app to make a folder, onto a folder to add it, or between icons to reorder. Long-press for more options.")
                        .font(.footnote).foregroundStyle(.secondary)
                        .padding(.horizontal).padding(.top, 8)
                    LCAppGridView(apps: apps, isSearching: false, editing: true,
                                  onSettings: { m in dismiss(); onSettings(m) },
                                  onEditLayout: {}, openFolderId: $openFolderId)
                }
                if let id = openFolderId {
                    LCFolderOverlay(folderId: id, allVisibleApps: apps, onSettings: { m in dismiss(); onSettings(m) }, onClose: { openFolderId = nil })
                        .zIndex(1)
                }
            }
            .navigationTitle("Edit Layout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        LCFolderPrompt.askName(title: "New Folder", confirm: "Create") { store.createFolder(named: $0) }
                    } label: { Label("New Folder", systemImage: "folder.badge.plus") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.font(.body.weight(.semibold))
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
