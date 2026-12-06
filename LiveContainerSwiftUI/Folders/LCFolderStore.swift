//
//  LCFolderStore.swift
//  LiveContainer – Enhanced Edition
//
//  Logical, metadata-only application folders.
//  Folders never move app bundles or data containers; they only store
//  stable app identifiers ("<bundleId>:<relativeBundlePath>", the same
//  identifier upstream already uses for custom sort order).
//

import Foundation
import SwiftUI
import Combine

struct LCAppFolder: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    /// Ordered stable app identifiers (see LCFolderStore.identifier(for:))
    var appIds: [String] = []
    var createdAt: Date = Date()
}

/// Root-level layout entry. Used only for ordering folders on the main screen.
struct LCFolderLayout: Codable {
    static let currentSchema = 1
    var schema: Int = LCFolderLayout.currentSchema
    var folders: [LCAppFolder] = []
}

enum LCAppLayoutStyle: String, CaseIterable {
    case list = "list"
    case grid = "grid"

    var displayName: String {
        switch self {
        case .list: return "List"
        case .grid: return "Icons"
        }
    }
}

final class LCFolderStore: ObservableObject {
    static let shared = LCFolderStore()

    static let storageKey = "LCAppFolderLayout"
    static let layoutStyleKey = "LCAppLayoutStyle"
    static let showFolderNamesKey = "LCFolderShowNames"

    @Published private(set) var folders: [LCAppFolder] = []

    private let defaults = LCUtils.appGroupUserDefault
    private var cancellables = Set<AnyCancellable>()

    private init() {
        load()
        // Privacy: an app that becomes hidden is removed from every folder so that
        // folder previews / metadata can never reveal it.
        DataManager.shared.model.$hiddenApps
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hidden in
                self?.purge(ids: Set(hidden.compactMap { LCFolderStore.identifier(for: $0) }))
            }
            .store(in: &cancellables)
        // Drop stale identifiers once the primary LiveContainer has loaded its app list.
        DataManager.shared.model.$apps
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.pruneUninstalled() }
            .store(in: &cancellables)
    }

    // MARK: Identifiers

    static func identifier(for app: LCAppModel) -> String? {
        LCAppSortManager.shared.getUniqueIdentifier(for: app)
    }

    // MARK: Persistence / migration

    private func load() {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            // Migration: installations without folder metadata start with an empty,
            // valid layout. Nothing about existing apps, sort order or settings changes.
            folders = []
            return
        }
        do {
            var layout = try JSONDecoder().decode(LCFolderLayout.self, from: data)
            if layout.schema > LCFolderLayout.currentSchema {
                // Written by a newer build – keep it untouched, show nothing rather than corrupt it.
                NSLog("[LCFolders] layout schema %d is newer than supported %d; folders disabled", layout.schema, LCFolderLayout.currentSchema)
                folders = []
                readOnly = true
                return
            }
            layout.schema = LCFolderLayout.currentSchema
            folders = sanitize(layout.folders)
        } catch {
            // Corrupt data: back it up instead of overwriting silently.
            defaults.set(data, forKey: Self.storageKey + ".corrupt")
            NSLog("[LCFolders] failed to decode layout: %@", error.localizedDescription)
            folders = []
        }
    }

    private var readOnly = false

    private func save() {
        guard !readOnly else { return }
        let layout = LCFolderLayout(folders: folders)
        if let data = try? JSONEncoder().encode(layout) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    /// Removes duplicates: an app can only live in one folder, once.
    private func sanitize(_ input: [LCAppFolder]) -> [LCAppFolder] {
        var seen = Set<String>()
        return input.map { folder in
            var f = folder
            f.appIds = folder.appIds.filter { seen.insert($0).inserted }
            return f
        }
    }

    private func mutate(_ block: (inout [LCAppFolder]) -> Void) {
        var copy = folders
        block(&copy)
        folders = sanitize(copy)
        save()
    }

    // MARK: Queries

    func folder(containing appId: String) -> LCAppFolder? {
        folders.first { $0.appIds.contains(appId) }
    }

    func folder(id: UUID) -> LCAppFolder? {
        folders.first { $0.id == id }
    }

    var allFolderedIds: Set<String> {
        Set(folders.flatMap { $0.appIds })
    }

    /// Resolves a folder's members against *visible* apps only. Hidden apps are never
    /// resolved here, so they cannot appear in previews or folder contents.
    func visibleApps(in folder: LCAppFolder, from visibleApps: [LCAppModel]) -> [LCAppModel] {
        var byId: [String: LCAppModel] = [:]
        for app in visibleApps {
            if let id = Self.identifier(for: app) { byId[id] = app }
        }
        return folder.appIds.compactMap { byId[$0] }
    }

    // MARK: Mutations

    @discardableResult
    func createFolder(named name: String, with appIds: [String] = [], at index: Int? = nil) -> LCAppFolder {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = LCAppFolder(name: trimmed.isEmpty ? "Folder" : trimmed, appIds: appIds)
        mutate { folders in
            // moving apps: remove from any other folder first
            for i in folders.indices {
                folders[i].appIds.removeAll { appIds.contains($0) }
            }
            if let index, index >= 0, index <= folders.count {
                folders.insert(folder, at: index)
            } else {
                folders.append(folder)
            }
        }
        return folder
    }

    func rename(folderId: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutate { folders in
            if let i = folders.firstIndex(where: { $0.id == folderId }) {
                folders[i].name = trimmed
            }
        }
    }

    /// Deleting a folder never uninstalls anything: member apps simply return to the main list.
    func deleteFolder(id: UUID) {
        mutate { $0.removeAll { $0.id == id } }
    }

    func move(appId: String, toFolder folderId: UUID, at index: Int? = nil) {
        mutate { folders in
            for i in folders.indices {
                folders[i].appIds.removeAll { $0 == appId }
            }
            if let i = folders.firstIndex(where: { $0.id == folderId }) {
                if let index, index >= 0, index <= folders[i].appIds.count {
                    folders[i].appIds.insert(appId, at: index)
                } else {
                    folders[i].appIds.append(appId)
                }
            }
        }
    }

    func removeFromFolder(appId: String) {
        mutate { folders in
            for i in folders.indices {
                folders[i].appIds.removeAll { $0 == appId }
            }
        }
    }

    func reorderApps(inFolder folderId: UUID, appIds: [String]) {
        mutate { folders in
            guard let i = folders.firstIndex(where: { $0.id == folderId }) else { return }
            // Keep members we don't know about (e.g. temporarily unavailable apps) at the end.
            let unknown = folders[i].appIds.filter { !appIds.contains($0) }
            folders[i].appIds = appIds.filter { folders[i].appIds.contains($0) } + unknown
        }
    }

    func reorderFolders(ids: [UUID]) {
        mutate { folders in
            let map = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0) })
            var result = ids.compactMap { map[$0] }
            result += folders.filter { !ids.contains($0.id) }
            folders = result
        }
    }

    func moveFolder(from source: Int, to destination: Int) {
        mutate { folders in
            guard folders.indices.contains(source) else { return }
            let f = folders.remove(at: source)
            folders.insert(f, at: min(max(0, destination), folders.count))
        }
    }

    /// Drag one app onto another: creates a folder containing both (iOS behaviour).
    @discardableResult
    func makeFolder(dropping draggedId: String, onto targetId: String, suggestedName: String) -> LCAppFolder? {
        guard draggedId != targetId else { return nil }
        if let existing = folder(containing: targetId) {
            move(appId: draggedId, toFolder: existing.id)
            return folder(id: existing.id)
        }
        return createFolder(named: suggestedName, with: [targetId, draggedId])
    }

    func purge(ids: Set<String>) {
        guard !ids.isEmpty, folders.contains(where: { !$0.appIds.filter(ids.contains).isEmpty }) else { return }
        mutate { folders in
            for i in folders.indices {
                folders[i].appIds.removeAll { ids.contains($0) }
            }
        }
    }

    /// Removes identifiers of apps that are no longer installed. Only runs in the primary
    /// LiveContainer (a secondary LC only sees shared apps and must not prune private ones).
    func pruneUninstalled() {
        let model = DataManager.shared.model
        guard model.multiLCStatus != 2 else { return }
        let all = model.apps + model.hiddenApps
        guard !all.isEmpty else { return }
        let known = Set(all.compactMap { Self.identifier(for: $0) })
        let stale = allFolderedIds.subtracting(known)
        purge(ids: stale)
    }

    /// Suggests an iOS-like folder name from an app's category or name.
    static func suggestedName(for apps: [LCAppModel]) -> String {
        if let category = apps.compactMap({ app -> String? in
            guard let path = app.appInfo.bundlePath(),
                  let plist = NSDictionary(contentsOfFile: path + "/Info.plist"),
                  let cat = plist["LSApplicationCategoryType"] as? String else { return nil }
            return cat.replacingOccurrences(of: "public.app-category.", with: "")
                .replacingOccurrences(of: "-", with: " ")
                .capitalized
        }).first {
            return category
        }
        return "Folder"
    }
}
