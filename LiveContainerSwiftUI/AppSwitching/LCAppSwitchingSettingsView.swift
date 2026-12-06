//
//  LCAppSwitchingSettingsView.swift
//  LiveContainer – Enhanced Edition
//

import SwiftUI

struct LCAppSwitchingSettingsView: View {
    private static let store = LCUtils.appGroupUserDefault

    @AppStorage(LCSwitchKey.enabled, store: store) private var enabled = true
    @AppStorage(LCSwitchKey.upstreamLaunchInMultitask) private var defaultMultitask = false   // upstream key
    @AppStorage(LCSwitchKey.fullscreen, store: store) private var fullscreen = false
    @AppStorage(LCSwitchKey.gestureEnabled, store: store) private var gestureEnabled = true
    @AppStorage(LCSwitchKey.gestureType, store: store) private var gestureType = LCSwitchGesture.swipeUp.rawValue
    @AppStorage(LCSwitchKey.buttonEnabled, store: store) private var buttonEnabled = false
    @AppStorage(LCSwitchKey.buttonSize, store: store) private var buttonSize = 52.0
    @AppStorage(LCSwitchKey.buttonOpacity, store: store) private var buttonOpacity = 0.85
    @AppStorage(LCSwitchKey.buttonAutoHide, store: store) private var buttonAutoHide = true
    @AppStorage(LCSwitchKey.keepRunning, store: store) private var keepRunning = true
    @AppStorage(LCSwitchKey.showSwitcher, store: store) private var showSwitcher = true
    @AppStorage(LCSwitchKey.standardModeReturn, store: store) private var standardReturn = true
    @AppStorage(LCSwitchKey.standardModeConfirm, store: store) private var standardConfirm = true
    @AppStorage("LCMultitaskMode", store: store) private var multitaskMode: MultitaskMode = .virtualWindow

    @AppStorage(LCFolderStore.layoutStyleKey, store: store) private var layoutStyle = LCAppLayoutStyle.list.rawValue

    var body: some View {
        Form {
            Section {
                Toggle("Enable Seamless App Switching", isOn: $enabled)
                Picker("Default Launch Mode", selection: $defaultMultitask) {
                    Text("Standard").tag(false)
                    Text("Multitasking").tag(true)
                }
                Toggle("Launch Apps Fullscreen", isOn: $fullscreen).disabled(!enabled)
                Toggle("Keep Previous Apps Running", isOn: $keepRunning).disabled(!enabled)
                Toggle("Show Running App Switcher", isOn: $showSwitcher).disabled(!enabled)
            } footer: {
                Text("Seamless switching uses LiveContainer's multitasking: each app runs in its own process, so you can return to the app list and come back without restarting it. Apps launched in Standard mode replace LiveContainer and must restart to switch.")
            }

            if multitaskMode == .nativeWindow {
                Section {
                    Label("Native Window mode is active. Apps open as separate iPad windows managed by iPadOS, so the gesture, home button and fullscreen options apply only to Virtual Window mode.", systemImage: "info.circle")
                        .font(.footnote)
                }
            }

            Section {
                Toggle("Three-Finger Gesture", isOn: $gestureEnabled)
                if gestureEnabled {
                    Picker("Gesture", selection: $gestureType) {
                        ForEach(LCSwitchGesture.allCases) { Text($0.displayName).tag($0.rawValue) }
                    }
                }
            } header: {
                Text("Return to LiveContainer")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Over a running app the gesture returns to the app list; in the app list it opens the switcher. It never blocks the app's own touches.")
                    if let note = LCSwitchGesture(rawValue: gestureType)?.note { Text(note) }
                    if UIAccessibility.isVoiceOverRunning || UIAccessibility.isZoomEnabled || UIAccessibility.isSwitchControlRunning {
                        Text("Paused while VoiceOver, Zoom or Switch Control is on, because they use multi-finger gestures.")
                            .foregroundStyle(.orange)
                    }
                }
            }
            .disabled(!enabled)

            Section {
                Toggle("Floating Home Button", isOn: $buttonEnabled)
                if buttonEnabled {
                    VStack(alignment: .leading) {
                        HStack { Text("Size"); Spacer(); Text("\(Int(buttonSize)) pt").foregroundStyle(.secondary) }
                        Slider(value: $buttonSize, in: 36...80, step: 2)
                    }
                    VStack(alignment: .leading) {
                        HStack { Text("Opacity"); Spacer(); Text("\(Int(buttonOpacity * 100))%").foregroundStyle(.secondary) }
                        Slider(value: $buttonOpacity, in: 0.2...1)
                    }
                    Toggle("Fade When Idle", isOn: $buttonAutoHide)
                }
            } footer: {
                Text("Tap to return to the app list, touch and hold for running apps, drag to move. It snaps to the nearest edge.")
            }
            .disabled(!enabled)

            Section {
                Toggle("Gesture & Button in Standard Mode", isOn: $standardReturn)
                if standardReturn {
                    Toggle("Ask Before Closing the App", isOn: $standardConfirm)
                }
            } header: {
                Text("Standard Mode Fallback")
            } footer: {
                Text("Apps that can't use multitasking run inside the LiveContainer process. Returning restarts LiveContainer automatically (no manual force-close), but the app's unsaved state is lost.")
            }
            .disabled(!enabled)

            Section {
                Picker("App List Layout", selection: $layoutStyle) {
                    ForEach(LCAppLayoutStyle.allCases, id: \.rawValue) { Text($0.displayName).tag($0.rawValue) }
                }
            } header: {
                Text("Layout")
            } footer: {
                Text("Folders work in both layouts. Use Edit Layout from the app list menu to drag apps into folders.")
            }

            Section {
                NavigationLink {
                    LCPerAppSwitchingList()
                } label: {
                    Text("Per-App Overrides")
                }
            }
        }
        .navigationTitle("Application Switching")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LCPerAppSwitchingList: View {
    @ObservedObject private var sharedModel = DataManager.shared.model

    private var apps: [LCAppModel] {
        // Hidden apps are only listed while unlocked.
        let list = sharedModel.apps + (sharedModel.isHiddenAppUnlocked ? sharedModel.hiddenApps : [])
        return list.sorted { $0.appInfo.displayName().localizedStandardCompare($1.appInfo.displayName()) == .orderedAscending }
    }

    var body: some View {
        List(apps, id: \.self) { app in
            NavigationLink {
                LCPerAppSwitchingView(model: app)
            } label: {
                HStack {
                    LCAppIconImage(model: app, size: 30)
                    Text(app.appInfo.displayName())
                    Spacer()
                    Text(modeName(app.uiIsMultitaskModeSpecificed)).foregroundStyle(.secondary).font(.callout)
                }
            }
        }
        .navigationTitle("Per-App Overrides")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func modeName(_ m: MultitaskSpecified) -> String {
        switch m {
        case .yes: return "Multitasking"
        case .no: return "Standard"
        default: return "Automatic"
        }
    }
}

struct LCPerAppSwitchingView: View {
    @ObservedObject var model: LCAppModel
    @State private var overlayDisabled = false

    var body: some View {
        Form {
            Section {
                // Reuses upstream's per-app MultitaskSpecified preference.
                Picker("Launch Mode", selection: $model.uiIsMultitaskModeSpecificed) {
                    Text("Automatic").tag(MultitaskSpecified.default)
                    Text("Standard").tag(MultitaskSpecified.no)
                    Text("Multitasking").tag(MultitaskSpecified.yes)
                }
            } footer: {
                Text("Automatic follows the Default Launch Mode. Choose Standard for apps that don't work with multitasking (some games, apps that need JIT on older iOS, or 32-bit apps).")
            }
            Section {
                Toggle("Disable Gesture & Home Button", isOn: $overlayDisabled)
                    .onChange(of: overlayDisabled) { LCAppSwitchSettings.setOverlayDisabled($0, for: model.appInfo) }
            } footer: {
                Text("Useful for games and emulators that use three-finger input.")
            }
        }
        .navigationTitle(model.appInfo.displayName())
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { overlayDisabled = LCAppSwitchSettings.overlayDisabled(for: model.appInfo) }
    }
}
