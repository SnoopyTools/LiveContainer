//
//  LCHomeScreenView.swift
//  LiveContainer – Enhanced Edition
//
//  iOS 18-style Home Screen for the Apps tab:
//  • fixed pages of 4 × 6 icons (6 × 5 on iPad), swiped sideways only
//  • a "Search" pill above the dock that turns into page dots while you swipe
//  • pull down, or tap the pill, for a Spotlight-style search screen
//  • Edit Home Screen: icons jiggle, drag one and the others move out of the way,
//    hold over an icon to make a folder, hold at the screen edge to change page
//

import SwiftUI
import UIKit

/// One slot on a Home Screen page.
enum LCHomeItem: Identifiable {
    case sideStore
    case help
    case add
    case entry(LCGridEntry)

    var id: String {
        switch self {
        case .sideStore, .help: return "x-sidestore"      // same slot: SideStore, or Help without it
        case .add: return "x-add"
        case .entry(let e): return e.id
        }
    }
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
    let onEditLayout: () -> Void           // List layout's sheet; the Home Screen edits in place
    @Binding var openFolderId: UUID?
    let showExtraPage: Bool
    @ViewBuilder let extraPage: () -> ExtraPage

    @ObservedObject private var store = LCFolderStore.shared
    @ObservedObject private var home = LCHomeLayoutStore.shared
    @ObservedObject private var wallpaper = LCWallpaperStore.shared
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false
    @Environment(\.horizontalSizeClass) private var hSize

    // Pager
    @State private var page = 0
    @State private var dragX: CGFloat = 0
    @State private var dragAxis: Axis?
    @State private var pullY: CGFloat = 0
    @State private var showDots = false
    @State private var dotsToken = 0

    // Search
    @FocusState private var searchFocused: Bool

    // Jiggle-mode dragging
    @State private var draggingId: String?
    @State private var dragLocation: CGPoint = .zero
    @State private var grabOffset: CGSize = .zero
    @State private var workingOrder: [String]?
    @State private var hoverId: String?
    @State private var hoverToken = 0
    @State private var folderTargetId: String?
    @State private var edgeDirection = 0
    @State private var edgeToken = 0

    private static var pillZoneHeight: CGFloat { 52 }
    private static var space: String { "lchome" }

    // MARK: Items and pages

    private var appsById: [String: LCAppModel] {
        var d: [String: LCAppModel] = [:]
        for a in apps { if let id = LCFolderStore.identifier(for: a) { d[id] = a } }
        return d
    }

    private var defaultItems: [LCHomeItem] {
        var result: [LCHomeItem] = []
        result.append(onOpenSideStore != nil ? .sideStore : .help)
        if showAddTile { result.append(.add) }
        result += LCFolderLayoutResolver.entries(apps: apps, folders: store.folders, isSearching: false).map { .entry($0) }
        return result
    }

    private var items: [LCHomeItem] {
        let defaults = defaultItems
        guard let workingOrder else { return home.ordered(defaults) }
        var byId: [String: LCHomeItem] = [:]
        for item in defaults { byId[item.id] = item }
        let ordered = workingOrder.compactMap { byId[$0] }
        let known = Set(workingOrder)
        return ordered + defaults.filter { !known.contains($0.id) }
    }

    private func pages(_ all: [LCHomeItem], perPage: Int) -> [[LCHomeItem]] {
        guard !all.isEmpty else { return [[]] }
        return stride(from: 0, to: all.count, by: perPage).map { Array(all[$0..<min($0 + perPage, all.count)]) }
    }

    private var recentApps: [LCAppModel] {
        Array(apps.sorted { ($0.appInfo.lastLaunched ?? .distantPast) > ($1.appInfo.lastLaunched ?? .distantPast) }.prefix(4))
    }

    private var searchResults: [LCAppModel] {
        let q = searchContext.query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return apps.filter {
            ($0.appInfo.displayName() ?? "").localizedCaseInsensitiveContains(q) ||
            ($0.appInfo.bundleIdentifier() ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    // MARK: Body

    var body: some View {
        GeometryReader { geo in
            let gridHeight = geo.size.height - Self.pillZoneHeight
            let m = LCHomeMetrics.make(width: geo.size.width, height: gridHeight, regular: hSize == .regular)
            let all = items
            let pageList = pages(all, perPage: m.columns * m.rows)
            let pageCount = pageList.count + (showExtraPage ? 1 : 0)
            let byId = appsById

            ZStack {
                if !wallpaper.hasWallpaper {
                    Color(UIColor.systemBackground).ignoresSafeArea()
                }
                LCWallpaperBackground()

                pagesArea(pageList: pageList, all: all, m: m, width: geo.size.width, height: geo.size.height, pageCount: pageCount, byId: byId)
                    .frame(height: geo.size.height)
                    // The Search pill sits a fixed distance under the last row, as measured on
                    // iOS 18 (its centre is about 10% of the screen width below the grid).
                    // Anchoring it to the grid keeps it clear of the dock.
                    .overlay(alignment: .top) {
                        pill(pageCount: pageCount, screenWidth: geo.size.width)
                            .padding(.top, m.topPadding + CGFloat(m.rows) * m.pitch + geo.size.width * 0.10
                                     - Self.pillSize(screenWidth: geo.size.width).height / 2)
                    }
                .environment(\.lcOnWallpaper, wallpaper.hasWallpaper)
                .opacity(home.searching ? 0 : 1)

                // Pull-down: the Home Screen frosts over as you pull, like Spotlight.
                if pullY > 0 && !home.searching {
                    Rectangle().fill(.ultraThinMaterial)
                        .ignoresSafeArea()
                        .opacity(Double(min(1, pullY / 140)))
                        .allowsHitTesting(false)
                }


                if home.editing {
                    VStack {
                        HStack {
                            Spacer()
                            Button("Done") { endEditing() }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.primary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(.regularMaterial))
                        }
                        .padding(.horizontal, 16)
                        .offset(y: -36)
                        Spacer()
                    }
                    .transition(.opacity)
                }
            }
            .onChange(of: pageCount) { count in
                if page > count - 1 { page = max(0, count - 1) }
            }
        }
        // The keyboard must never resize the Home Screen (it would shrink the icons).
        .ignoresSafeArea(.keyboard)
        .overlay {
            if home.searching {
                // Same icon size as the Home Screen, worked out from the screen width alone.
                searchScreen(m: LCHomeMetrics.make(width: UIScreen.main.bounds.width, height: nil, regular: hSize == .regular))
                    .transition(.opacity)
            }
        }
        .onDisappear {
            // Leaving the Apps tab ends search and jiggle mode.
            if home.searching { endSearch() }
            if home.editing { endEditing() }
        }
    }

    // MARK: Pages

    private func pagesArea(pageList: [[LCHomeItem]], all: [LCHomeItem], m: LCHomeMetrics, width: CGFloat, height: CGFloat, pageCount: Int, byId: [String: LCAppModel]) -> some View {
        let onExtraPage = showExtraPage && page == pageList.count
        return ZStack(alignment: .topLeading) {
            // Background layer: in jiggle mode, swipes on empty space change page and a tap ends editing.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { if home.editing { endEditing() } }
                .gesture(pagerGesture(width: width, pageCount: pageCount, onExtraPage: onExtraPage),
                         including: home.editing ? .all : .subviews)

            HStack(spacing: 0) {
                ForEach(pageList.indices, id: \.self) { index in
                    pageView(pageList[index], pageIndex: index, m: m, all: all, width: width, pageCount: pageList.count, byId: byId)
                        .frame(width: width, height: height, alignment: .top)
                }
                if showExtraPage {
                    ScrollView { extraPage().padding(.top, 8) }
                        .frame(width: width, height: height)
                }
            }
            .frame(width: width, alignment: .leading)
            .offset(x: -CGFloat(page) * width + dragX, y: pullY * 0.3)

            // The icon being dragged in jiggle mode floats under the finger.
            if let id = draggingId, let item = all.first(where: { $0.id == id }) {
                tile(item, iconSize: m.icon, editing: true)
                    .frame(width: m.icon + 20, height: m.pitch, alignment: .top)
                    .scaleEffect(1.1)
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                    .position(x: dragLocation.x - grabOffset.width, y: dragLocation.y - grabOffset.height)
                    .allowsHitTesting(false)
            }
        }
        .coordinateSpace(name: Self.space)
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(pagerGesture(width: width, pageCount: pageCount, onExtraPage: onExtraPage),
                             including: home.editing ? .subviews : .all)
    }

    private func pageView(_ pageItems: [LCHomeItem], pageIndex: Int, m: LCHomeMetrics, all: [LCHomeItem], width: CGFloat, pageCount: Int, byId: [String: LCAppModel]) -> some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(m.icon), spacing: m.gap), count: m.columns), spacing: 0) {
                ForEach(pageItems) { item in
                    tile(item, iconSize: m.icon, editing: home.editing)
                        .frame(height: m.pitch, alignment: .top)
                        .opacity(item.id == draggingId ? 0 : 1)
                        .scaleEffect(item.id == folderTargetId ? 1.15 : 1)
                        .highPriorityGesture(editDragGesture(item: item, all: all, m: m, width: width, pageCount: pageCount, byId: byId),
                                             including: home.editing ? .all : .subviews)
                }
            }
            .padding(.top, m.topPadding)

            if pageIndex == 0 && apps.isEmpty {
                Text("lc.appList.installTip".loc)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .modifier(LCTileLabelStyle(onWallpaper: wallpaper.hasWallpaper))
                    .padding(24)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func tile(_ item: LCHomeItem, iconSize: CGFloat, editing: Bool) -> some View {
        switch item {
        case .sideStore:
            Button { if !editing { onOpenSideStore?() } } label: {
                LCHomeActionTile(title: "SideStore", iconSize: iconSize, editing: editing) {
                    Image(uiImage: BuiltInSideStoreAppInfo.shared.iconIsDarkIcon(darkModeIcon))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open SideStore")
        case .help:
            Button { if !editing { onHelp() } } label: {
                LCHomeActionTile(title: "Help", iconSize: iconSize, editing: editing) {
                    LCSymbolIcon(systemName: "questionmark")
                }
            }
            .buttonStyle(.plain)
        case .add:
            if editing {
                addTileLabel(iconSize: iconSize, editing: true)
            } else {
                Menu {
                    Button { onInstallFromFile() } label: { Label("lc.appList.installFromIpa".loc, systemImage: "doc.badge.plus") }
                    Button { onInstallFromURL() } label: { Label("lc.appList.installFromUrl".loc, systemImage: "link.badge.plus") }
                    Button { onOpenLink() } label: { Label("lc.appList.openLink".loc, systemImage: "link") }
                } label: {
                    addTileLabel(iconSize: iconSize, editing: false)
                }
                .disabled(isInstalling)
                .accessibilityLabel("Add App")
            }
        case .entry(let entry):
            switch entry {
            case .folder(let folder):
                LCFolderTile(folder: folder, apps: store.visibleApps(in: folder, from: apps), iconSize: iconSize, editing: editing,
                             onOpen: { withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { openFolderId = folder.id } },
                             onEditLayout: { startEditing() })
            case .app(let model, _):
                LCAppTile(model: model, iconSize: iconSize, editing: editing, onSettings: onSettings, onEditLayout: { startEditing() })
            }
        }
    }

    private func addTileLabel(iconSize: CGFloat, editing: Bool) -> some View {
        LCHomeActionTile(title: isInstalling ? "Installing…" : "Add App", iconSize: iconSize, editing: editing) {
            ZStack {
                LCSymbolIcon(systemName: isInstalling ? nil : "plus")
                if isInstalling {
                    ProgressView().progressViewStyle(.circular)
                }
            }
        }
    }

    // MARK: Pager

    /// One drag decides its direction once: sideways flips pages, downwards pulls search in.
    /// The page itself never scrolls vertically.
    private func pagerGesture(width: CGFloat, pageCount: Int, onExtraPage: Bool) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .local)
            .onChanged { value in
                guard !home.searching, draggingId == nil else { return }
                if dragAxis == nil {
                    dragAxis = abs(value.translation.width) > abs(value.translation.height) ? .horizontal : .vertical
                    if dragAxis == .horizontal { revealDots() }
                }
                if dragAxis == .horizontal {
                    var dx = value.translation.width
                    if (page == 0 && dx > 0) || (page >= pageCount - 1 && dx < 0) { dx /= 3 }   // rubber band at the ends
                    dragX = dx
                } else if !onExtraPage && !home.editing {
                    pullY = max(0, value.translation.height)
                }
            }
            .onEnded { value in
                defer { dragAxis = nil }
                guard !home.searching, draggingId == nil else { return }
                if dragAxis == .horizontal {
                    let predicted = value.predictedEndTranslation.width
                    var target = page
                    if (predicted < -width / 2 || value.translation.width < -width / 3) && page < pageCount - 1 { target += 1 }
                    if (predicted > width / 2 || value.translation.width > width / 3) && page > 0 { target -= 1 }
                    withAnimation(.interactiveSpring(response: 0.38, dampingFraction: 0.86)) {
                        page = target
                        dragX = 0
                    }
                    hideDotsSoon()
                } else {
                    let pulled = pullY > 70
                    if pulled { beginSearch() }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { pullY = 0 }
                }
            }
    }

    // MARK: Search pill / page dots

    /// iOS 18 Search pill, measured on a 709 px-wide iPhone 15 Pro Max screenshot:
    /// 148 × 57 px, corner radius 28.5 px (fully rounded).
    static func pillSize(screenWidth: CGFloat) -> CGSize {
        CGSize(width: screenWidth * 148 / 709, height: screenWidth * 57 / 709)
    }

    private func pill(pageCount: Int, screenWidth: CGFloat) -> some View {
        let dots = (showDots || home.editing) && pageCount > 1
        let size = Self.pillSize(screenWidth: screenWidth)
        return Button {
            if !home.editing { beginSearch() }
        } label: {
            ZStack {
                if dots {
                    HStack(spacing: 9) {
                        ForEach(0..<pageCount, id: \.self) { i in
                            Circle()
                                .fill(Color.white.opacity(i == page ? 0.95 : 0.45))
                                .frame(width: 7, height: 7)
                        }
                    }
                    .transition(.opacity)
                } else {
                    // Measured on an iOS 18 screenshot (iPhone 15 Pro Max): "S" cap height 9.2 pt → 13 pt text,
                    // magnifier 10.3 pt wide → 12 pt symbol, about 5 pt between them.
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Search")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .opacity(0.88)
                    .transition(.opacity)
                }
            }
            .foregroundColor(.white)
            // Exactly iOS size; only grows if there are so many pages the dots need more room.
            .padding(.horizontal, dots ? 12 : 0)
            .frame(minWidth: size.width)
            .frame(height: size.height)
            .background(
                RoundedRectangle(cornerRadius: size.height / 2, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2), value: dots)
        .accessibilityLabel(dots ? "Page \(page + 1) of \(pageCount)" : "Search")
    }

    private func revealDots() {
        dotsToken += 1
        withAnimation(.easeInOut(duration: 0.15)) { showDots = true }
    }

    private func hideDotsSoon() {
        dotsToken += 1
        let token = dotsToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            guard token == dotsToken else { return }
            withAnimation(.easeInOut(duration: 0.25)) { showDots = false }
        }
    }

    // MARK: Spotlight-style search

    private func beginSearch() {
        guard !home.editing else { return }
        withAnimation(.easeOut(duration: 0.22)) { home.searching = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { searchFocused = true }
    }

    private func endSearch() {
        searchFocused = false
        searchContext.query = ""
        withAnimation(.easeIn(duration: 0.2)) { home.searching = false }
    }

    private func searchScreen(m: LCHomeMetrics) -> some View {
        let query = searchContext.query.trimmingCharacters(in: .whitespaces)
        let results = searchResults
        let platterIcon = m.icon
        return ZStack {
            Rectangle().fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .ignoresSafeArea()
            Color.black.opacity(0.12).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if query.isEmpty {
                        if !recentApps.isEmpty {
                            sectionHeader("Suggestions")
                            platter(recentApps, iconSize: platterIcon)
                        }
                    } else if results.isEmpty {
                        Text("No Results")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else {
                        sectionHeader("Apps")
                        platter(results, iconSize: platterIcon)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboardIfAvailable()
            .contentShape(Rectangle())
            .onTapGesture {
                // Tap empty space: hide the keyboard, or close search if there's nothing typed.
                if query.isEmpty { endSearch() } else { searchFocused = false }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            searchField
                .padding(.horizontal, 12)
                .padding(.bottom, searchFocused ? 8 : 40)
        }
        .environment(\.lcOnWallpaper, true)
        .ignoresSafeArea(.container, edges: .bottom)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(.white.opacity(0.62))
            .padding(.leading, 4)
    }

    private func platter(_ list: [LCAppModel], iconSize: CGFloat) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: hSize == .regular ? 6 : 4), spacing: 18) {
            ForEach(list, id: \.self) { app in
                LCAppTile(model: app, iconSize: iconSize, editing: false,
                          onSettings: { model in endSearch(); onSettings(model) },
                          onEditLayout: { endSearch(); startEditing() })
                    .simultaneousGesture(TapGesture().onEnded { endSearch() })
            }
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.white.opacity(0.12))
        )
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 22, weight: .medium))
                .foregroundColor(.white.opacity(0.75))
            ZStack(alignment: .leading) {
                if searchContext.query.isEmpty {
                    Text("Search")
                        .font(.system(size: 24))
                        .foregroundColor(.white.opacity(0.6))
                        .allowsHitTesting(false)
                }
                TextField("", text: $searchContext.query)
                    .font(.system(size: 24))
                    .foregroundColor(.white)
                    .focused($searchFocused)
                    .submitLabel(.search)
                    .disableAutocorrection(true)
                    .textInputAutocapitalization(.never)
                    .onSubmit {
                        if let first = searchResults.first {
                            endSearch()
                            LCAppLauncher.launch(first)
                        }
                    }
            }
            if !searchContext.query.isEmpty {
                Button { searchContext.query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white.opacity(0.6))
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 58)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.white.opacity(0.22))
        )
        .accessibilityElement(children: .contain)
    }

    // MARK: Jiggle mode

    private func startEditing() {
        guard !home.editing else { return }
        if home.searching { endSearch() }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.easeInOut(duration: 0.2)) { home.editing = true }
    }

    private func endEditing() {
        withAnimation(.easeInOut(duration: 0.2)) {
            home.editing = false
            draggingId = nil
            workingOrder = nil
            folderTargetId = nil
        }
    }

    /// Centre of slot `index` (global index across pages) relative to the current page.
    private func slotCenter(_ index: Int, m: LCHomeMetrics) -> CGPoint {
        let perPage = m.columns * m.rows
        let local = index - page * perPage
        let col = ((local % m.columns) + m.columns) % m.columns
        let row = Int((Double(local) / Double(m.columns)).rounded(.down))
        return CGPoint(x: m.margin + CGFloat(col) * (m.icon + m.gap) + m.icon / 2,
                       y: m.topPadding + CGFloat(row) * m.pitch + m.pitch / 2)
    }

    private func editDragGesture(item: LCHomeItem, all: [LCHomeItem], m: LCHomeMetrics, width: CGFloat, pageCount: Int, byId: [String: LCAppModel]) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if draggingId == nil {
                    let order = all.map(\.id)
                    guard let index = order.firstIndex(of: item.id) else { return }
                    let center = slotCenter(index, m: m)
                    grabOffset = CGSize(width: value.startLocation.x - center.x, height: value.startLocation.y - center.y)
                    workingOrder = order
                    draggingId = item.id
                    UISelectionFeedbackGenerator().selectionChanged()
                }
                dragLocation = value.location
                dragMoved(to: value.location, m: m, width: width, pageCount: pageCount)
            }
            .onEnded { _ in finishDrag(byId: byId) }
    }

    private func dragMoved(to location: CGPoint, m: LCHomeMetrics, width: CGFloat, pageCount: Int) {
        guard let draggingId, var order = workingOrder else { return }

        // Hold near the left or right edge to change page.
        let direction = location.x < 26 ? -1 : (location.x > width - 26 ? 1 : 0)
        if direction != edgeDirection {
            edgeDirection = direction
            edgeToken += 1
            if direction != 0 { scheduleEdgeFlip(token: edgeToken, pageCount: pageCount, m: m, width: width) }
        }

        // Which slot is under the dragged icon's centre.
        let iconPoint = CGPoint(x: location.x - grabOffset.width, y: location.y - grabOffset.height)
        let perPage = m.columns * m.rows
        let col = min(m.columns - 1, max(0, Int((iconPoint.x - m.margin + m.gap / 2) / (m.icon + m.gap))))
        let row = min(m.rows - 1, max(0, Int((iconPoint.y - m.topPadding) / m.pitch)))
        let target = min(order.count - 1, page * perPage + row * m.columns + col)
        guard let current = order.firstIndex(of: draggingId), target >= 0 else { return }

        // Over the middle of another icon: get ready to make (or add to) a folder.
        let slot = slotCenter(target, m: m)
        let iconCentreY = m.topPadding + CGFloat(row) * m.pitch + m.icon / 2
        let nearCentre = abs(iconPoint.x - slot.x) < m.icon * 0.3 && abs(iconPoint.y - iconCentreY) < m.icon * 0.3
        let targetId = order[target]
        let draggedIsApp = draggingId.hasPrefix("a-")
        let targetTakesApps = targetId.hasPrefix("a-") || targetId.hasPrefix("f-")
        if nearCentre && targetId != draggingId && draggedIsApp && targetTakesApps {
            if hoverId != targetId {
                hoverId = targetId
                hoverToken += 1
                let token = hoverToken
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    guard token == hoverToken, hoverId == targetId, self.draggingId != nil else { return }
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { folderTargetId = targetId }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
            return
        }

        hoverId = nil
        hoverToken += 1
        if folderTargetId != nil {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { folderTargetId = nil }
        }
        // Everywhere else: the other icons move out of the way.
        if current != target {
            order.remove(at: current)
            order.insert(draggingId, at: min(target, order.count))
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { workingOrder = order }
        }
    }

    private func scheduleEdgeFlip(token: Int, pageCount: Int, m: LCHomeMetrics, width: CGFloat) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard token == edgeToken, edgeDirection != 0, draggingId != nil else { return }
            let pagesWithIcons = max(1, pageCount - (showExtraPage ? 1 : 0))
            let newPage = page + edgeDirection
            guard newPage >= 0, newPage < pagesWithIcons else { return }
            revealDots()
            withAnimation(.interactiveSpring(response: 0.38, dampingFraction: 0.86)) { page = newPage }
            hideDotsSoon()
            dragMoved(to: dragLocation, m: m, width: width, pageCount: pageCount)
            // Keep flipping while the finger stays at the edge.
            scheduleEdgeFlip(token: token, pageCount: pageCount, m: m, width: width)
        }
    }

    private func finishDrag(byId: [String: LCAppModel]) {
        guard let dragged = draggingId, var order = workingOrder else { return }
        edgeDirection = 0
        edgeToken += 1
        hoverToken += 1

        if let targetId = folderTargetId, dragged.hasPrefix("a-") {
            let draggedAppId = String(dragged.dropFirst(2))
            if targetId.hasPrefix("f-"), let uuid = UUID(uuidString: String(targetId.dropFirst(2))) {
                withAnimation(.spring()) { store.move(appId: draggedAppId, toFolder: uuid) }
            } else if targetId.hasPrefix("a-") {
                let targetAppId = String(targetId.dropFirst(2))
                let names = [byId[targetAppId], byId[draggedAppId]].compactMap { $0 }
                var newFolder: LCAppFolder?
                withAnimation(.spring()) {
                    newFolder = store.makeFolder(dropping: draggedAppId, onto: targetAppId,
                                                 suggestedName: LCFolderStore.suggestedName(for: names))
                }
                if let newFolder, let index = order.firstIndex(of: targetId) {
                    // The new folder takes the target app's place, like iOS.
                    order[index] = "f-" + newFolder.id.uuidString
                }
            }
            order.removeAll { $0 == dragged }
        }

        home.save(order: order)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            draggingId = nil
            workingOrder = nil
            folderTargetId = nil
            hoverId = nil
        }
    }
}

// MARK: - Small views

/// An icon-and-label tile for things that aren't guest apps (SideStore, Add App, Help).
struct LCHomeActionTile<Icon: View>: View {
    let title: String
    let iconSize: CGFloat
    var editing: Bool = false
    @ViewBuilder let icon: () -> Icon
    @Environment(\.lcOnWallpaper) private var onWallpaper

    var body: some View {
        VStack(spacing: 6) {
            icon()
                .frame(width: iconSize, height: iconSize)
                .clipShape(RoundedRectangle(cornerRadius: iconSize * 0.2237, style: .continuous))
                .modifier(LCWiggle(active: editing))
            Text(title)
                .font(LCHomeMetrics.labelFont)
                .lineLimit(1)
                .frame(width: iconSize + 20)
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
