//
//  LCHomeScreenView.swift
//  LiveContainer – Enhanced Edition
//
//  iOS-style Home Screen for the Apps tab: no navigation bar, fixed pages of
//  4 × 6 icons (6 × 5 on iPad) that you swipe sideways through, SideStore and
//  "Add App" as ordinary icons, and a search field revealed by pulling down.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// One slot on a Home Screen page.
enum LCHomeItem: Identifiable {
    case sideStore
    case help
    case add
    case entry(LCGridEntry)

    var id: String {
        switch self {
        case .sideStore: return "x-sidestore"
        case .help: return "x-help"
        case .add: return "x-add"
        case .entry(let e): return e.id
        }
    }
}

private struct LCPullOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct LCHomeScreenView<ExtraPage: View>: View {
    let apps: [LCAppModel]                 // visible apps, in the current sort order
    @ObservedObject var searchContext: SearchContext
    let showAddTile: Bool                  // false in a secondary LiveContainer
    let isInstalling: Bool
    let onInstallFromFile: () -> Void
    let onInstallFromURL: () -> Void
    let onOpenLink: () -> Void
    let onOpenSideStore: (() -> Void)?     // nil when SideStore isn't built in
    let onHelp: () -> Void
    let onSettings: (LCAppModel) -> Void
    let onEditLayout: () -> Void
    @Binding var openFolderId: UUID?
    let showExtraPage: Bool
    @ViewBuilder let extraPage: () -> ExtraPage

    @ObservedObject private var store = LCFolderStore.shared
    @ObservedObject private var wallpaper = LCWallpaperStore.shared
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false
    @Environment(\.horizontalSizeClass) private var hSize

    @State private var page = 0
    @State private var searching = false
    @State private var hovered: String?
    @FocusState private var searchFocused: Bool

    private var columns: Int { hSize == .regular ? 6 : 4 }
    private var rows: Int { hSize == .regular ? 5 : 6 }
    private var perPage: Int { columns * rows }

    // MARK: Items and pages

    private var appsById: [String: LCAppModel] {
        var d: [String: LCAppModel] = [:]
        for a in apps { if let id = LCFolderStore.identifier(for: a) { d[id] = a } }
        return d
    }

    private var gridEntries: [LCGridEntry] {
        LCFolderLayoutResolver.entries(apps: apps, folders: store.folders, isSearching: false)
    }

    private var items: [LCHomeItem] {
        var result: [LCHomeItem] = []
        result.append(onOpenSideStore != nil ? .sideStore : .help)
        if showAddTile { result.append(.add) }
        result += gridEntries.map { .entry($0) }
        return result
    }

    private var pages: [[LCHomeItem]] {
        let all = items
        guard !all.isEmpty else { return [[]] }
        return stride(from: 0, to: all.count, by: perPage).map {
            Array(all[$0..<min($0 + perPage, all.count)])
        }
    }

    private var searchResults: [LCAppModel] {
        let q = searchContext.debouncedQuery
        guard !q.isEmpty else {
            return apps.sorted { ($0.appInfo.displayName() ?? "").localizedCaseInsensitiveCompare($1.appInfo.displayName() ?? "") == .orderedAscending }
        }
        return apps.filter {
            ($0.appInfo.displayName() ?? "").localizedCaseInsensitiveContains(q) ||
            ($0.appInfo.bundleIdentifier() ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    // MARK: Body

    var body: some View {
        let byId = appsById
        let pageList = pages
        GeometryReader { geo in
            let iconSize = fittedIconSize(for: geo.size)
            ZStack {
                if !wallpaper.hasWallpaper {
                    Color(UIColor.systemBackground).ignoresSafeArea()
                }
                LCWallpaperBackground()

                TabView(selection: $page) {
                    ForEach(pageList.indices, id: \.self) { index in
                        pageView(pageList[index], index: index, iconSize: iconSize, height: geo.size.height, byId: byId)
                            .tag(index)
                    }
                    if showExtraPage {
                        ScrollView { extraPage().padding(.top, 8) }
                            .tag(pageList.count)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: wallpaper.hasWallpaper ? .never : .always))
                .environment(\.lcOnWallpaper, wallpaper.hasWallpaper)
                .opacity(searching ? 0 : 1)

                if searching {
                    searchView(iconSize: iconSize)
                        .transition(.opacity)
                }
            }
        }
        .onChange(of: pageList.count) { count in
            let last = count - 1 + (showExtraPage ? 1 : 0)
            if page > last { page = max(0, last) }
        }
    }

    /// Shrinks icons on short screens so six rows always fit.
    private func fittedIconSize(for size: CGSize) -> CGFloat {
        let preferred: CGFloat = hSize == .regular ? 72 : 60
        let usable = size.height - 60                          // page dots and margins
        let perRow = usable / CGFloat(rows)
        return max(44, min(preferred, perRow - 34))            // label + minimum gap
    }

    // MARK: Pages

    private func pageView(_ items: [LCHomeItem], index: Int, iconSize: CGFloat, height: CGFloat, byId: [String: LCAppModel]) -> some View {
        let tileHeight = iconSize + 26
        let rowSpacing = max(6, (height - 60 - CGFloat(rows) * tileHeight) / CGFloat(rows))
        let space = "lchomepage\(index)"
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                GeometryReader { g in
                    Color.clear.preference(key: LCPullOffsetKey.self, value: g.frame(in: .named(space)).minY)
                }
                .frame(height: 0)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: rowSpacing) {
                    ForEach(items) { item in
                        tile(item, iconSize: iconSize, byId: byId)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)

                if index == 0 && apps.isEmpty {
                    Text("lc.appList.installTip".loc)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .modifier(LCTileLabelStyle(onWallpaper: wallpaper.hasWallpaper))
                        .padding(24)
                }
            }
            .frame(minHeight: height - 40, alignment: .top)
        }
        .coordinateSpace(name: space)
        .onPreferenceChange(LCPullOffsetKey.self) { offset in
            // Pulling the page down past ~70 pt reveals search, like Spotlight.
            if offset > 70 && !searching { beginSearch() }
        }
        .onDrop(of: [UTType.plainText], delegate: LCRootDropDelegate())
    }

    @ViewBuilder
    private func tile(_ item: LCHomeItem, iconSize: CGFloat, byId: [String: LCAppModel]) -> some View {
        switch item {
        case .sideStore:
            Button { onOpenSideStore?() } label: {
                LCHomeActionTile(title: "SideStore", iconSize: iconSize) {
                    Image(uiImage: BuiltInSideStoreAppInfo.shared.iconIsDarkIcon(darkModeIcon))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open SideStore")
        case .help:
            Button { onHelp() } label: {
                LCHomeActionTile(title: "Help", iconSize: iconSize) {
                    LCSymbolIcon(systemName: "questionmark")
                }
            }
            .buttonStyle(.plain)
        case .add:
            Menu {
                Button { onInstallFromFile() } label: { Label("lc.appList.installFromIpa".loc, systemImage: "doc.badge.plus") }
                Button { onInstallFromURL() } label: { Label("lc.appList.installFromUrl".loc, systemImage: "link.badge.plus") }
                Button { onOpenLink() } label: { Label("lc.appList.openLink".loc, systemImage: "link") }
            } label: {
                LCHomeActionTile(title: isInstalling ? "Installing…" : "Add App", iconSize: iconSize) {
                    if isInstalling {
                        ZStack {
                            LCSymbolIcon(systemName: nil)
                            ProgressView().progressViewStyle(.circular)
                        }
                    } else {
                        LCSymbolIcon(systemName: "plus")
                    }
                }
            }
            .disabled(isInstalling)
            .accessibilityLabel("Add App")
        case .entry(let entry):
            switch entry {
            case .folder(let folder):
                LCFolderTile(folder: folder, apps: store.visibleApps(in: folder, from: apps), iconSize: iconSize, editing: false,
                             onOpen: { withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { openFolderId = folder.id } },
                             onEditLayout: onEditLayout)
                    .onDrag { LCDragPayload.provider(folder: folder.id) }
                    .onDrop(of: [UTType.plainText], delegate: dropDelegate(entry, iconSize: iconSize, byId: byId))
                    .scaleEffect(hovered == entry.id ? 1.12 : 1)
            case .app(let model, let appId):
                LCAppTile(model: model, iconSize: iconSize, editing: false, onSettings: onSettings, onEditLayout: onEditLayout)
                    .onDrag { LCDragPayload.provider(app: appId) }
                    .onDrop(of: [UTType.plainText], delegate: dropDelegate(entry, iconSize: iconSize, byId: byId))
                    .scaleEffect(hovered == entry.id ? 1.12 : 1)
            }
        }
    }

    private func dropDelegate(_ entry: LCGridEntry, iconSize: CGFloat, byId: [String: LCAppModel]) -> LCGridDropDelegate {
        LCGridDropDelegate(
            target: entry,
            tileSize: CGSize(width: iconSize + 16, height: iconSize + 26),
            rootAppIdsInOrder: {
                gridEntries.compactMap { if case .app(_, let id) = $0 { return id } else { return nil } }
            },
            onCommitRootOrder: { ids in
                let mgr = LCAppSortManager.shared
                mgr.customSortOrder = ids + mgr.customSortOrder.filter { !ids.contains($0) }
                if mgr.appSortType != .custom { mgr.appSortType = .custom }
            },
            appLookup: { byId[$0] },
            hovered: $hovered)
    }

    // MARK: Search

    private func beginSearch() {
        withAnimation(.easeOut(duration: 0.2)) { searching = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { searchFocused = true }
    }

    private func endSearch() {
        searchFocused = false
        searchContext.query = ""
        withAnimation(.easeIn(duration: 0.2)) { searching = false }
    }

    private func searchView(iconSize: CGFloat) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search", text: $searchContext.query)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .disableAutocorrection(true)
                        .textInputAutocapitalization(.never)
                    if !searchContext.query.isEmpty {
                        Button { searchContext.query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(UIColor.tertiarySystemFill)))

                Button("lc.common.cancel".loc) { endSearch() }
            }
            .padding(.horizontal)
            .padding(.top, 8)

            ScrollView {
                let results = searchResults
                if results.isEmpty {
                    Text("No Results").foregroundStyle(.secondary).padding(.top, 40)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 18) {
                        ForEach(results, id: \.self) { app in
                            LCAppTile(model: app, iconSize: iconSize, editing: false,
                                      onSettings: { m in endSearch(); onSettings(m) },
                                      onEditLayout: { endSearch(); onEditLayout() })
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
            .scrollDismissesKeyboardIfAvailable()
        }
        .background(Rectangle().fill(.ultraThinMaterial).ignoresSafeArea())
    }
}

// MARK: - Small views

/// An icon-and-label tile for things that aren't guest apps (SideStore, Add App, Help).
struct LCHomeActionTile<Icon: View>: View {
    let title: String
    let iconSize: CGFloat
    @ViewBuilder let icon: () -> Icon
    @Environment(\.lcOnWallpaper) private var onWallpaper

    var body: some View {
        VStack(spacing: 6) {
            icon()
                .frame(width: iconSize, height: iconSize)
                .clipShape(RoundedRectangle(cornerRadius: iconSize * 0.2237, style: .continuous))
            Text(title)
                .font(.caption2)
                .lineLimit(1)
                .frame(width: iconSize + 16)
                .modifier(LCTileLabelStyle(onWallpaper: onWallpaper))
        }
        .contentShape(Rectangle())
    }
}

/// A plain app-icon-shaped square with an SF Symbol, for Add App and Help.
struct LCSymbolIcon: View {
    let systemName: String?

    var body: some View {
        GeometryReader { g in
            ZStack {
                Rectangle().fill(.regularMaterial)
                if let systemName {
                    Image(systemName: systemName)
                        .font(.system(size: g.size.width * 0.42, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }
}

private extension View {
    @ViewBuilder func scrollDismissesKeyboardIfAvailable() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.immediately)
        } else {
            self
        }
    }
}
