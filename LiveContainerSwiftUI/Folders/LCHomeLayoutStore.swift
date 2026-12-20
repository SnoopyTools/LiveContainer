//
//  LCHomeLayoutStore.swift
//  LiveContainer – Enhanced Edition
//
//  The Home Screen's own icon order, like iOS: apps, folders, SideStore and
//  Add App can sit anywhere. Also holds the jiggle-mode and search state that
//  the dock and Settings need to see.
//

import SwiftUI

final class LCHomeLayoutStore: ObservableObject {
    static let shared = LCHomeLayoutStore()
    private static let orderKey = "LCHomeRootOrder"

    /// Item ids in Home Screen order (see `LCHomeItem.id`). Empty = follow the sort setting.
    @Published private(set) var rootOrder: [String]
    /// Jiggle mode on the Home Screen.
    @Published var editing = false
    /// The Spotlight-style search screen is open (the dock hides).
    @Published var searching = false

    private init() {
        rootOrder = LCUtils.appGroupUserDefault.stringArray(forKey: Self.orderKey) ?? []
    }

    func save(order: [String]) {
        rootOrder = order
        LCUtils.appGroupUserDefault.set(order, forKey: Self.orderKey)
    }

    /// Back to the order given by Settings → Home Screen → Sort by.
    func reset() {
        rootOrder = []
        LCUtils.appGroupUserDefault.removeObject(forKey: Self.orderKey)
    }

    /// Applies the saved order to the current items. Items the saved order doesn't
    /// know (new apps, new folders) keep their default place relative to each other
    /// and go after the saved ones; items that no longer exist are dropped.
    func ordered(_ defaults: [LCHomeItem]) -> [LCHomeItem] {
        guard !rootOrder.isEmpty else { return defaults }
        var byId: [String: LCHomeItem] = [:]
        for item in defaults { byId[item.id] = item }
        var result: [LCHomeItem] = []
        var used = Set<String>()
        for id in rootOrder {
            if let item = byId[id], !used.contains(id) {
                result.append(item)
                used.insert(id)
            }
        }
        for item in defaults where !used.contains(item.id) {
            result.append(item)
        }
        return result
    }
}

// MARK: - Small shared modifiers

/// Attaches a context menu only while `enabled` (no menu in jiggle mode, like iOS).
struct LCContextMenuIf<MenuContent: View>: ViewModifier {
    let enabled: Bool
    @ViewBuilder let menu: () -> MenuContent

    func body(content: Content) -> some View {
        if enabled {
            content.contextMenu { menu() }
        } else {
            content
        }
    }
}

/// The Home Screen jiggle.
struct LCWiggle: ViewModifier {
    let active: Bool
    @State private var phase = false
    // Each icon starts at a slightly different point so they don't move in lockstep.
    @State private var delay = Double.random(in: 0...0.12)

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(active ? (phase ? 1.6 : -1.6) : 0))
            .animation(active ? .easeInOut(duration: 0.13).repeatForever(autoreverses: true).delay(delay) : .default, value: phase)
            .onAppear { phase = active }
            .onChange(of: active) { phase = $0 }
    }
}
