//
//  LCAppSwitchSettings.swift
//  LiveContainer – Enhanced Edition
//
//  All Application Switching preferences live in the app-group defaults so that
//  the launcher, LiveProcess guests and standard-mode guests (TweakLoader) read the
//  same values. Keys are prefixed "LCSwitch".
//

import Foundation
import UIKit

enum LCSwitchGesture: String, CaseIterable, Identifiable {
    case swipeUp = "swipeUp3"
    case swipeDown = "swipeDown3"
    case tap = "tap3"

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .swipeUp: return "Three-finger swipe up"
        case .swipeDown: return "Three-finger swipe down"
        case .tap: return "Three-finger tap"
        }
    }
    var note: String? {
        switch self {
        case .tap: return "iOS also uses a three-finger tap for the Undo/Redo bar in text fields."
        default: return nil
        }
    }
}

enum LCSwitchKey {
    static let enabled = "LCSwitchEnabled"
    static let fullscreen = "LCSwitchFullscreen"
    static let gestureEnabled = "LCSwitchGestureEnabled"
    static let gestureType = "LCSwitchGestureType"
    static let buttonEnabled = "LCSwitchFloatingButton"
    static let buttonSize = "LCSwitchButtonSize"
    static let buttonOpacity = "LCSwitchButtonOpacity"
    static let buttonAutoHide = "LCSwitchButtonAutoHide"
    static let buttonPosX = "LCSwitchButtonPosX"
    static let buttonPosY = "LCSwitchButtonPosY"
    static let keepRunning = "LCSwitchKeepRunning"
    static let showSwitcher = "LCSwitchShowSwitcher"
    static let standardModeReturn = "LCSwitchStandardReturn"
    static let standardModeConfirm = "LCSwitchStandardReturnConfirm"
    /// Per-app (stored in LCAppInfo.plist): disable gesture + floating button for this app.
    static let perAppDisableOverlay = "LCSwitchDisableOverlay"
    /// Upstream key (UserDefaults.standard of the launcher) – reused for "Default launch mode".
    static let upstreamLaunchInMultitask = "LCLaunchInMultitaskMode"
}

@objc final class LCAppSwitchSettings: NSObject {
    private static var d: UserDefaults { LCUtils.appGroupUserDefault }

    private static func bool(_ key: String, _ def: Bool) -> Bool {
        (d.object(forKey: key) as? Bool) ?? def
    }
    private static func double(_ key: String, _ def: Double) -> Double {
        (d.object(forKey: key) as? Double) ?? def
    }

    @objc static var enabled: Bool { bool(LCSwitchKey.enabled, true) }
    @objc static var fullscreen: Bool { enabled && bool(LCSwitchKey.fullscreen, false) }
    @objc static var gestureEnabled: Bool { enabled && bool(LCSwitchKey.gestureEnabled, true) }
    static var gestureType: LCSwitchGesture {
        LCSwitchGesture(rawValue: d.string(forKey: LCSwitchKey.gestureType) ?? "") ?? .swipeUp
    }
    @objc static var buttonEnabled: Bool { enabled && bool(LCSwitchKey.buttonEnabled, false) }
    static var buttonSize: Double { min(80, max(36, double(LCSwitchKey.buttonSize, 52))) }
    static var buttonOpacity: Double { min(1, max(0.2, double(LCSwitchKey.buttonOpacity, 0.85))) }
    static var buttonAutoHide: Bool { bool(LCSwitchKey.buttonAutoHide, true) }
    @objc static var keepRunning: Bool { bool(LCSwitchKey.keepRunning, true) }
    @objc static var showSwitcher: Bool { enabled && bool(LCSwitchKey.showSwitcher, true) }

    static var buttonPosition: CGPoint {
        get { CGPoint(x: double(LCSwitchKey.buttonPosX, 0.92), y: double(LCSwitchKey.buttonPosY, 0.72)) }
        set {
            d.set(Double(newValue.x), forKey: LCSwitchKey.buttonPosX)
            d.set(Double(newValue.y), forKey: LCSwitchKey.buttonPosY)
        }
    }

    static func overlayDisabled(for appInfo: LCAppInfo?) -> Bool {
        guard let appInfo else { return false }
        return (appInfo.info().object(forKey: LCSwitchKey.perAppDisableOverlay) as? Bool) ?? false
    }

    static func setOverlayDisabled(_ disabled: Bool, for appInfo: LCAppInfo) {
        if disabled {
            appInfo.info().setObject(true, forKey: LCSwitchKey.perAppDisableOverlay as NSString)
        } else {
            appInfo.info().removeObject(forKey: LCSwitchKey.perAppDisableOverlay)
        }
        appInfo.save()
    }
}
