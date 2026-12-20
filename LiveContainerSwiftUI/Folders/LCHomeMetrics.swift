//
//  LCHomeMetrics.swift
//  LiveContainer – Enhanced Edition
//
//  Home Screen geometry matched to iOS 18. Measured on an iPhone 15 Pro Max
//  screenshot 709 px wide: icon 113 px, gap between icons 51.5 px, row pitch
//  180 px. Side margins come out equal to the gaps, as on the real Home Screen.
//  Everything is kept as a fraction of screen width so it scales to any iPhone.
//

import SwiftUI
import UIKit

struct LCHomeMetrics {
    let columns: Int
    let rows: Int
    let icon: CGFloat      // icon side
    let gap: CGFloat       // horizontal gap between icons
    let margin: CGFloat    // left/right margin of the grid
    let pitch: CGFloat     // top of one row to the top of the next
    let topPadding: CGFloat

    private static let referenceWidth: CGFloat = 709
    private static let iconRatio: CGFloat = 113 / referenceWidth
    private static let gapRatio: CGFloat = 51.5 / referenceWidth
    private static let pitchRatio: CGFloat = 180 / referenceWidth

    /// - Parameters:
    ///   - width: the page width (screen width)
    ///   - height: height available for the rows, or nil for the dock
    static func make(width: CGFloat, height: CGFloat?, regular: Bool) -> LCHomeMetrics {
        if regular {
            // iPad: 6 × 5, margins equal to gaps.
            let columns = 6, rows = 5
            var icon = min(80, width * 0.085)
            var gap = (width - CGFloat(columns) * icon) / CGFloat(columns + 1)
            var pitch = icon * (pitchRatio / iconRatio)
            if let height, pitch * CGFloat(rows) > height - 16 {
                let s = (height - 16) / (pitch * CGFloat(rows))
                icon *= s; pitch *= s
                gap = (width - CGFloat(columns) * icon) / CGFloat(columns + 1)
            }
            return LCHomeMetrics(columns: columns, rows: rows, icon: icon, gap: gap, margin: gap, pitch: pitch, topPadding: 16)
        }

        let columns = 4, rows = 6
        var icon = width * iconRatio
        var gap = width * gapRatio
        var pitch = width * pitchRatio
        let topPadding: CGFloat = 14
        // Smaller iPhones: shrink everything together so six rows still fit.
        if let height {
            let maxPitch = (height - topPadding) / CGFloat(rows)
            if pitch > maxPitch {
                let s = maxPitch / pitch
                icon *= s; gap *= s; pitch = maxPitch
            }
        }
        let margin = (width - CGFloat(columns) * icon - CGFloat(columns - 1) * gap) / 2
        return LCHomeMetrics(columns: columns, rows: rows, icon: icon, gap: gap, margin: margin, pitch: pitch, topPadding: topPadding)
    }

    /// Labels under Home Screen icons (iOS uses 12 pt).
    static let labelFont = Font.system(size: 12)
}
