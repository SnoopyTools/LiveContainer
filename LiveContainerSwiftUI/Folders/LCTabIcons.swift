//
//  LCTabIcons.swift
//  LiveContainer – Enhanced Edition
//
//  Tab bar icons drawn like iOS app icons: a coloured, glossy squircle with a
//  white glyph. Rendered once as UIImages with .alwaysOriginal so the tab bar
//  keeps their colours instead of tinting them.
//

import UIKit
import SwiftUI

enum LCTabIcon: CaseIterable {
    case sources, apps, tweaks, settings

    private var symbol: String {
        switch self {
        case .sources: return "books.vertical.fill"
        case .apps: return "square.grid.2x2.fill"
        case .tweaks: return "wrench.and.screwdriver.fill"
        case .settings: return "gearshape.fill"
        }
    }

    /// Top and bottom gradient colours, in the spirit of Apple's own icons.
    private var colors: (UIColor, UIColor) {
        switch self {
        case .sources:  return (UIColor(red: 1.00, green: 0.62, blue: 0.20, alpha: 1), UIColor(red: 0.96, green: 0.38, blue: 0.10, alpha: 1))
        case .apps:     return (UIColor(red: 0.30, green: 0.68, blue: 1.00, alpha: 1), UIColor(red: 0.05, green: 0.38, blue: 0.95, alpha: 1))
        case .tweaks:   return (UIColor(red: 0.72, green: 0.45, blue: 1.00, alpha: 1), UIColor(red: 0.45, green: 0.20, blue: 0.86, alpha: 1))
        case .settings: return (UIColor(red: 0.62, green: 0.64, blue: 0.68, alpha: 1), UIColor(red: 0.36, green: 0.38, blue: 0.42, alpha: 1))
        }
    }

    private static var cache: [String: UIImage] = [:]

    var image: UIImage { image(size: 28) }

    /// The icon drawn at `size` points (Home Screen size for the dock).
    func image(size side: CGFloat) -> UIImage {
        let key = "\(self)-\(Int(side.rounded()))"
        if let cached = Self.cache[key] { return cached }
        let size = CGSize(width: side, height: side)
        let rect = CGRect(origin: .zero, size: size)
        let rendered = UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            UIBezierPath(roundedRect: rect, cornerRadius: side * 0.2237).addClip()

            let (top, bottom) = colors
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [top.cgColor, bottom.cgColor] as CFArray,
                                         locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: side), options: [])
            }

            let config = UIImage.SymbolConfiguration(pointSize: side * 0.5, weight: .semibold)
            if let glyph = UIImage(systemName: symbol, withConfiguration: config)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                let g = glyph.size
                glyph.draw(in: CGRect(x: (side - g.width) / 2, y: (side - g.height) / 2, width: g.width, height: g.height))
            }
        }.withRenderingMode(.alwaysOriginal)
        Self.cache[key] = rendered
        return rendered
    }

    /// Tab item label: the coloured icon with the tab's title under it.
    func label(_ title: String) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(uiImage: image)
        }
    }
}
