//
//  LCHomeScreenSettingsView.swift
//  LiveContainer – Enhanced Edition
//
//  Settings → Home Screen. Holds the options that used to sit in the app list's
//  top-right "Sort by" menu: sort order, layout, Edit Layout, new folder and wallpaper.
//

import SwiftUI

struct LCHomeScreenSettingsView: View {
    @ObservedObject private var sortManager = LCAppSortManager.shared
    @ObservedObject private var wallpaper = LCWallpaperStore.shared
    @ObservedObject private var folderStore = LCFolderStore.shared
    @AppStorage(LCFolderStore.layoutStyleKey, store: LCUtils.appGroupUserDefault) private var layoutStyle = LCAppLayoutStyle.grid.rawValue
    @AppStorage(LCWallpaperStore.dimKey, store: LCUtils.appGroupUserDefault) private var dimWallpaper = true

    @State private var customSortPresent = false
    @State private var editLayoutPresent = false

    var body: some View {
        Form {
            Section {
                Picker("Layout", selection: $layoutStyle) {
                    Text("Home Screen").tag(LCAppLayoutStyle.grid.rawValue)
                    Text("List").tag(LCAppLayoutStyle.list.rawValue)
                }
            } footer: {
                Text("Home Screen shows your apps as icons, 4 across and 6 down, with more pages to the right. Pull down on the Home Screen to search.")
            }

            Section {
                Picker("Sort by", selection: $sortManager.appSortType) {
                    ForEach(AppSortType.allCases, id: \.self) { sortType in
                        Label(sortType.displayName, systemImage: sortType.systemImage).tag(sortType)
                    }
                }
                .onChange(of: sortManager.appSortType) { newValue in
                    // Picking a sort order rearranges the Home Screen by it.
                    LCHomeLayoutStore.shared.reset()
                    if newValue == .custom { customSortPresent = true }
                }
                if sortManager.appSortType == .custom {
                    Button {
                        customSortPresent = true
                    } label: {
                        Label("lc.appList.sort.customManage".loc, systemImage: "slider.horizontal.3")
                    }
                }
            } header: {
                Text("Order")
            }

            Section {
                Button {
                    if layoutStyle == LCAppLayoutStyle.grid.rawValue {
                        // Jiggle mode on the Home Screen itself, like iOS.
                        DataManager.shared.model.selectedTab = .apps
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            withAnimation { LCHomeLayoutStore.shared.editing = true }
                        }
                    } else {
                        editLayoutPresent = true
                    }
                } label: {
                    Label(layoutStyle == LCAppLayoutStyle.grid.rawValue ? "Edit Home Screen" : "Edit Layout",
                          systemImage: "square.grid.3x3.square")
                }
                Button {
                    LCFolderPrompt.askName(title: "New Folder", confirm: "Create") { name in
                        withAnimation { _ = folderStore.createFolder(named: name) }
                    }
                } label: {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
            } header: {
                Text("Folders")
            } footer: {
                Text("While editing, drag an icon and the others move out of the way. Hold it over another app to make a folder, or at the edge of the screen to move it to another page. Choosing a sort order rearranges the Home Screen by it.")
            }

            Section {
                if let image = wallpaper.image {
                    HStack {
                        Spacer()
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 120, height: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(Color.black.opacity(dimWallpaper ? 0.25 : 0)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)))
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
                Button {
                    wallpaper.pickPhoto()
                } label: {
                    Label(wallpaper.hasWallpaper ? "Change Wallpaper…" : "Choose Wallpaper…", systemImage: "photo")
                }
                if wallpaper.hasWallpaper {
                    Toggle("Dim Wallpaper", isOn: $dimWallpaper)
                    Button(role: .destructive) {
                        wallpaper.remove()
                    } label: {
                        Label("Remove Wallpaper", systemImage: "trash")
                    }
                }
            } header: {
                Text("Wallpaper")
            }
        }
        .navigationTitle("Home Screen")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $customSortPresent) {
            LCCustomSortView()
                .environmentObject(DataManager.shared.model)
                .environmentObject(LCAppSortManager.shared)
        }
        .sheet(isPresented: $editLayoutPresent) {
            LCEditLayoutView(apps: sortManager.sortedApps, onSettings: { _ in })
                .environmentObject(DataManager.shared.model)
                .environmentObject(LCAppSortManager.shared)
        }
    }
}
