//
//  LCDock.swift
//  LiveContainer – Enhanced Edition
//
//  Replaces the tab bar with an iOS 18-style dock: the Sources, Apps, Tweaks and
//  Settings icons at full Home Screen size, lined up with the Home Screen columns,
//  on a frosted platter, with no labels. A small dot marks the current tab.
//

import SwiftUI
import UIKit

struct LCDockTab: Identifiable {
    let id: LCTabIdentifier
    let icon: LCTabIcon
    let title: String
}

struct LCDockView: View {
    @Binding var selection: LCTabIdentifier
    let tabs: [LCDockTab]
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        let width = UIScreen.main.bounds.width
        let m = LCHomeMetrics.make(width: width, height: nil, regular: hSize == .regular)
        let platterInset = max(8, m.margin * 0.42)          // platter edge sits inside the outer icons
        let vPad = m.icon * 0.2

        HStack(spacing: m.gap) {
            ForEach(tabs) { tab in
                Button {
                    if selection != tab.id { selection = tab.id }
                } label: {
                    Image(uiImage: tab.icon.image(size: m.icon))
                        .resizable()
                        .frame(width: m.icon, height: m.icon)
                        .overlay(alignment: .bottom) {
                            Circle()
                                .fill(Color.white.opacity(selection == tab.id ? 0.9 : 0))
                                .frame(width: 5, height: 5)
                                .offset(y: vPad * 0.6)
                        }
                }
                .buttonStyle(LCDockButtonStyle())
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab.id ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(.vertical, vPad)
        .frame(width: width - platterInset * 2)
        .background(
            RoundedRectangle(cornerRadius: m.icon * 0.55, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .frame(maxWidth: .infinity)
        // Sit low like the real dock, partly over the home indicator area.
        .padding(.bottom, -18)
    }
}

/// Presses dim the icon like the Home Screen does.
private struct LCDockButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.25 : 0)
    }
}

extension View {
    /// Adds the dock under a tab's content and hides the system tab bar.
    func lcDock(selection: Binding<LCTabIdentifier>, tabs: [LCDockTab]) -> some View {
        self
            .safeAreaInset(edge: .bottom, spacing: 0) {
                LCDockView(selection: selection, tabs: tabs)
            }
            .lcHideSystemTabBar()
    }

    @ViewBuilder func lcHideSystemTabBar() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbar(.hidden, for: .tabBar)
        } else {
            self
        }
    }
}
