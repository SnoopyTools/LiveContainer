//
//  LCAppSwitchManager.swift
//  LiveContainer – Enhanced Edition
//
//  Seamless return-to-launcher and app switching built on upstream's
//  virtual-window multitasking (guest apps run in LiveProcess extension
//  processes and are shown as DecoratedAppSceneViewController windows inside
//  the launcher). "Returning to the launcher" therefore just minimises the guest
//  windows; the guest processes keep running until iOS or the user ends them.
//

import UIKit
import SwiftUI
import Combine

@available(iOS 16.0, *)
@objc final class LCAppSwitchManager: NSObject, UIGestureRecognizerDelegate {
    @objc static let shared = LCAppSwitchManager()

    private var gestureRecognizers: [UIGestureRecognizer] = []
    private var floatingButton: LCFloatingHomeButton?
    private var syncTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private weak var attachedWindow: UIWindow?
    private var lastReturn = Date.distantPast

    /// Posted by TweakLoader inside LiveProcess guests (see TweakLoader/LCGuestReturn.m).
    static let returnNotificationName = "com.kdt.livecontainer.enhanced.returnToLauncher"

    private var dock: MultitaskDockManager { MultitaskDockManager.shared }

    private override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged),
                                               name: UserDefaults.didChangeNotification, object: LCUtils.appGroupUserDefault)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged),
                                               name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged),
                                               name: UIAccessibility.zoomStatusDidChangeNotification, object: nil)
        let observer = UnsafeRawPointer(Unmanaged.passUnretained(self).toOpaque())
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), observer, { _, _, _, _, _ in
            DispatchQueue.main.async {
                // Only the foreground LiveContainer reacts (LC1/LC2 share the notification name).
                guard UIApplication.shared.applicationState == .active,
                      LCAppSwitchSettings.gestureEnabled else { return }
                LCAppSwitchManager.shared.returnFromGuestGesture()
            }
        }, Self.returnNotificationName as CFString, nil, .deliverImmediately)
        dock.$apps
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
    }

    // MARK: - Hooks from DecoratedAppSceneViewController

    /// Called once a virtual window for a guest app has been created.
    @objc func windowDidLaunch(_ vc: DecoratedAppSceneViewController, dataUUID: String) {
        DispatchQueue.main.async {
            if LCAppSwitchSettings.enabled {
                if !LCAppSwitchSettings.keepRunning {
                    self.closeAll(except: dataUUID)
                } else if LCAppSwitchSettings.fullscreen {
                    // Behave like a standalone app: other apps keep running but are hidden.
                    self.dock.minimizeAllWindows(except: vc)
                }
                if LCAppSwitchSettings.fullscreen {
                    self.dock.hideDockToSide()
                }
            }
            self.refresh()
        }
    }

    // MARK: - State

    struct RunningApp: Identifiable {
        let id: String              // data container folder name (dataUUID)
        let name: String
        let appInfo: LCAppInfo?
        let containerName: String?
        let isProcessAlive: Bool?   // nil = unknown (native window mode)
        let isVisible: Bool
        let isFrontmost: Bool
        let isNativeWindow: Bool
    }

    private func decoratedVC(_ app: DockAppModel) -> DecoratedAppSceneViewController? {
        app.view?._viewDelegate() as? DecoratedAppSceneViewController
    }

    private func isVisible(_ view: UIView?) -> Bool {
        guard let view else { return false }
        return !view.isHidden && view.alpha > 0.05 && view.superview != nil
    }

    /// Dock UUID of the top-most visible guest window, if any.
    var frontmostVisibleUUID: String? {
        let host = dock.windowHostingView
        for sub in host.subviews.reversed() where isVisible(sub) {
            if let app = dock.apps.first(where: { $0.view === sub }) { return app.appUUID }
        }
        return nil
    }

    @objc var isGuestVisible: Bool { frontmostVisibleUUID != nil }

    var runningApps: [RunningApp] {
        let front = frontmostVisibleUUID
        return dock.apps.map { app in
            let vc = decoratedVC(app)
            let containerName = app.appInfo?.containers.first(where: { $0.folderName == app.appUUID })?.name
            return RunningApp(
                id: app.appUUID,
                name: app.appInfo?.displayName() ?? app.appName,
                appInfo: app.appInfo,
                containerName: containerName,
                isProcessAlive: vc.map { $0.appSceneVC.isAppRunning },
                isVisible: isVisible(app.view),
                isFrontmost: app.appUUID == front,
                isNativeWindow: app.view == nil)
        }
    }

    // MARK: - Actions

    fileprivate func returnFromGuestGesture() {
        guard isGuestVisible, !frontmostOverlayDisabled else { return }
        returnToLauncher()
    }

    @objc func returnToLauncher() {
        guard !dock.apps.isEmpty else { return }
        lastReturn = Date()
        dock.minimizeAllWindows()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.refresh() }
    }

    @discardableResult
    @objc func switchTo(dataUUID: String) -> Bool {
        guard let app = dock.apps.first(where: { $0.appUUID == dataUUID }) else { return false }
        if app.view == nil {
            // iPad native window mode: ask the system to bring the scene forward.
            if #available(iOS 16.1, *) { return MultitaskWindowManager.openExistingAppWindow(dataUUID: dataUUID) }
            return false
        }
        if LCAppSwitchSettings.fullscreen || UserDefaults.lcShared().bool(forKey: "LCMaxOneAppOnStage") {
            dock.minimizeAllWindows(except: decoratedVC(app))
        }
        let found = dock.bringMultitaskViewToFront(uuid: dataUUID)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.refresh() }
        return found
    }

    @objc func close(dataUUID: String) {
        guard let app = dock.apps.first(where: { $0.appUUID == dataUUID }),
              let vc = decoratedVC(app) else { return }
        vc.closeWindow()
    }

    @objc func closeAll(except keep: String? = nil) {
        for app in dock.apps where app.appUUID != keep {
            decoratedVC(app)?.closeWindow()
        }
    }

    @objc func presentSwitcher() {
        guard let top = LCAppLauncher.topViewController() else { return }
        if top is UIHostingController<LCAppSwitcherView> { return }
        let host = UIHostingController(rootView: LCAppSwitcherView())
        host.modalPresentationStyle = .pageSheet
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        top.present(host, animated: true)
    }

    // MARK: - Overlays (gesture + floating button)

    @objc private func settingsChanged() {
        DispatchQueue.main.async { self.refresh() }
    }

    /// Accessibility features that use multi-finger gestures take priority.
    private var accessibilityConflict: Bool {
        UIAccessibility.isVoiceOverRunning || UIAccessibility.isZoomEnabled || UIAccessibility.isSwitchControlRunning
    }

    private var frontmostOverlayDisabled: Bool {
        guard let uuid = frontmostVisibleUUID,
              let app = dock.apps.first(where: { $0.appUUID == uuid }) else { return false }
        return LCAppSwitchSettings.overlayDisabled(for: app.appInfo)
    }

    @objc func refresh() {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.refresh() }; return }
        // Overlays only apply to virtual windows (iPad native windows are system-managed).
        let hasApps = dock.apps.contains(where: { $0.view != nil })
        let window = dock.windowHostingView.window

        // Gesture
        let wantGesture = hasApps && LCAppSwitchSettings.gestureEnabled && !accessibilityConflict
        if wantGesture, let window {
            installGesture(on: window)
        } else {
            removeGesture()
        }

        // Floating button: shown over a visible guest window (acts as "Home"),
        // hidden in the launcher where the toolbar switcher is available.
        let wantButton = hasApps && LCAppSwitchSettings.buttonEnabled && isGuestVisible && !frontmostOverlayDisabled
        if wantButton, let window {
            let button = floatingButton ?? LCFloatingHomeButton(onTap: { [weak self] in self?.returnToLauncher() },
                                                                 onLongPress: { [weak self] in self?.presentSwitcher() })
            floatingButton = button
            if button.superview !== window { window.addSubview(button) }
            window.bringSubviewToFront(button)
            button.applySettings()
            button.show()
        } else {
            floatingButton?.hide()
        }

        // Lightweight visibility sync while guests exist (upstream dock can show/hide windows too).
        if hasApps, syncTimer == nil {
            syncTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
                self?.syncButtonVisibility()
            }
        } else if !hasApps {
            syncTimer?.invalidate()
            syncTimer = nil
        }
    }

    private func syncButtonVisibility() {
        guard LCAppSwitchSettings.buttonEnabled else { return }
        let shouldShow = isGuestVisible && !frontmostOverlayDisabled
        if shouldShow != (floatingButton?.isShown ?? false) { refresh() }
    }

    private func installGesture(on window: UIWindow) {
        let type = LCAppSwitchSettings.gestureType
        if attachedWindow === window,
           let existing = gestureRecognizers.first,
           existing.name == type.rawValue { return }
        removeGesture()
        let gr: UIGestureRecognizer
        switch type {
        case .swipeUp, .swipeDown:
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(handleGesture(_:)))
            swipe.numberOfTouchesRequired = 3
            swipe.direction = type == .swipeUp ? .up : .down
            gr = swipe
        case .tap:
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleGesture(_:)))
            tap.numberOfTouchesRequired = 3
            gr = tap
        }
        gr.name = type.rawValue
        // Never steal touches from the guest app or system gestures.
        gr.cancelsTouchesInView = false
        gr.delaysTouchesBegan = false
        gr.delaysTouchesEnded = false
        gr.delegate = self
        window.addGestureRecognizer(gr)
        gestureRecognizers = [gr]
        attachedWindow = window
    }

    private func removeGesture() {
        gestureRecognizers.forEach { $0.view?.removeGestureRecognizer($0) }
        gestureRecognizers.removeAll()
        attachedWindow = nil
    }

    @objc private func handleGesture(_ gr: UIGestureRecognizer) {
        guard gr.state == .ended || gr.state == .recognized else { return }
        // The same swipe may also arrive from the guest via Darwin notification;
        // don't turn the second delivery into "open switcher".
        guard Date().timeIntervalSince(lastReturn) > 1.0 else { return }
        if isGuestVisible {
            if frontmostOverlayDisabled { return }
            returnToLauncher()
        } else if LCAppSwitchSettings.showSwitcher, !dock.apps.isEmpty {
            presentSwitcher()
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}

// MARK: - Floating home button

@available(iOS 16.0, *)
final class LCFloatingHomeButton: UIView {
    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let icon = UIImageView(image: UIImage(systemName: "house.fill"))
    private let onTap: () -> Void
    private let onLongPress: () -> Void
    private var hideWork: DispatchWorkItem?
    private(set) var isShown = false

    init(onTap: @escaping () -> Void, onLongPress: @escaping () -> Void) {
        self.onTap = onTap
        self.onLongPress = onLongPress
        super.init(frame: CGRect(x: 0, y: 0, width: 52, height: 52))
        blur.clipsToBounds = true
        blur.frame = bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(blur)
        icon.tintColor = .label
        icon.contentMode = .scaleAspectFit
        addSubview(icon)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 6
        layer.shadowOffset = CGSize(width: 0, height: 2)
        alpha = 0
        isAccessibilityElement = true
        accessibilityLabel = "Return to LiveContainer"
        accessibilityHint = "Double tap to go to the app list. Touch and hold to show running apps."
        accessibilityTraits = .button

        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        let lp = UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:)))
        lp.minimumPressDuration = 0.45
        addGestureRecognizer(lp)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        addGestureRecognizer(pan)
        autoresizingMask = []
        NotificationCenter.default.addObserver(self, selector: #selector(reposition), name: UIDevice.orientationDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    func applySettings() {
        let size = CGFloat(LCAppSwitchSettings.buttonSize)
        let center = self.center
        bounds = CGRect(x: 0, y: 0, width: size, height: size)
        blur.layer.cornerRadius = size / 2
        let inset = size * 0.28
        icon.frame = bounds.insetBy(dx: inset, dy: inset)
        if center == .zero || !isShown { reposition() } else { self.center = center }
    }

    @objc private func reposition() {
        guard let sv = superview else { return }
        let area = sv.bounds.inset(by: sv.safeAreaInsets)
        let p = LCAppSwitchSettings.buttonPosition
        center = clamp(CGPoint(x: area.minX + p.x * area.width, y: area.minY + p.y * area.height), in: area)
    }

    private func clamp(_ p: CGPoint, in area: CGRect) -> CGPoint {
        let r = bounds.width / 2
        return CGPoint(x: min(max(p.x, area.minX + r), area.maxX - r),
                       y: min(max(p.y, area.minY + r), area.maxY - r))
    }

    func show() {
        let target = CGFloat(LCAppSwitchSettings.buttonOpacity)
        if !isShown {
            isShown = true
            reposition()
            transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.75, initialSpringVelocity: 0.4) {
                self.alpha = target
                self.transform = .identity
            }
        } else if hideWork == nil && alpha > 0 && alpha != target && alpha > target * 0.5 {
            alpha = target
        }
        scheduleAutoHide()
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        hideWork?.cancel(); hideWork = nil
        UIView.animate(withDuration: 0.2) { self.alpha = 0 } completion: { _ in
            if !self.isShown { self.removeFromSuperview() }
        }
    }

    /// Auto-hide fades the button down (it stays touchable) after a few seconds idle.
    private func scheduleAutoHide() {
        hideWork?.cancel()
        guard LCAppSwitchSettings.buttonAutoHide, !UIAccessibility.isVoiceOverRunning else { hideWork = nil; return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isShown else { return }
            UIView.animate(withDuration: 0.4) { self.alpha = max(0.12, CGFloat(LCAppSwitchSettings.buttonOpacity) * 0.3) }
            self.hideWork = nil
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private func wake() {
        UIView.animate(withDuration: 0.15) { self.alpha = CGFloat(LCAppSwitchSettings.buttonOpacity) }
        scheduleAutoHide()
    }

    @objc private func tapped() {
        wake()
        UIView.animate(withDuration: 0.1, animations: { self.transform = CGAffineTransform(scaleX: 0.88, y: 0.88) }) { _ in
            UIView.animate(withDuration: 0.12) { self.transform = .identity }
        }
        onTap()
    }

    @objc private func longPressed(_ gr: UILongPressGestureRecognizer) {
        if gr.state == .began {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onLongPress()
        }
    }

    @objc private func panned(_ gr: UIPanGestureRecognizer) {
        guard let sv = superview else { return }
        let area = sv.bounds.inset(by: sv.safeAreaInsets)
        switch gr.state {
        case .began, .changed:
            wake()
            let t = gr.translation(in: sv)
            center = clamp(CGPoint(x: center.x + t.x, y: center.y + t.y), in: area)
            gr.setTranslation(.zero, in: sv)
        case .ended, .cancelled:
            // snap to nearest horizontal edge like AssistiveTouch
            let r = bounds.width / 2 + 6
            let x = center.x < area.midX ? area.minX + r : area.maxX - r
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.3) {
                self.center = self.clamp(CGPoint(x: x, y: self.center.y), in: area)
            }
            LCAppSwitchSettings.buttonPosition = CGPoint(x: (x - area.minX) / max(1, area.width),
                                                         y: (center.y - area.minY) / max(1, area.height))
        default: break
        }
    }
}
