//
//  LCAppSwitcherView.swift
//  LiveContainer – Enhanced Edition
//
//  Running-application switcher. Only reports what the multitasking layer
//  actually knows: an app whose LiveProcess has exited is shown as
//  "Not running" instead of being claimed as alive.
//

import SwiftUI

@available(iOS 16.0, *)
struct LCAppSwitcherView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var dock = MultitaskDockManager.shared
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false
    @State private var tick = 0
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var apps: [LCAppSwitchManager.RunningApp] {
        _ = tick
        _ = dock.apps.count
        return LCAppSwitchManager.shared.runningApps
    }

    var body: some View {
        NavigationView {
            List {
                if apps.isEmpty {
                    Section {
                        VStack(spacing: 8) {
                            Image(systemName: "square.stack.3d.up.slash").font(.largeTitle).foregroundStyle(.secondary)
                            Text("No apps are running").font(.headline)
                            Text("Apps opened in multitasking mode stay running here when you return to LiveContainer.")
                                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    }
                } else {
                    Section {
                        ForEach(apps) { app in row(app) }
                    } footer: {
                        Text("Apps run as separate processes. iOS may end them under memory pressure; they are then shown as not running.")
                    }
                }
            }
            .navigationTitle("Running Apps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close All", role: .destructive) {
                        LCAppSwitchManager.shared.closeAll()
                    }
                    .disabled(apps.allSatisfy { $0.isNativeWindow })
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.font(.body.weight(.semibold))
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        dismiss()
                        LCAppSwitchManager.shared.returnToLauncher()
                    } label: {
                        Label("Open Another App", systemImage: "square.grid.2x2")
                    }
                }
            }
            .onReceive(timer) { _ in tick &+= 1 }
        }
    }

    @ViewBuilder
    private func row(_ app: LCAppSwitchManager.RunningApp) -> some View {
        HStack(spacing: 12) {
            Group {
                if let info = app.appInfo {
                    Image(uiImage: info.iconIsDarkIcon(darkModeIcon)).resizable()
                } else {
                    Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
                }
            }
            .aspectRatio(contentMode: .fit)
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name).font(.body.weight(.semibold)).lineLimit(1)
                    if app.isFrontmost {
                        Text("Active").font(.caption2.weight(.bold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor.opacity(0.2)))
                    }
                }
                HStack(spacing: 6) {
                    statusLabel(app)
                    if let c = app.containerName, !c.isEmpty {
                        Text("· \(c)").lineLimit(1)
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !app.isNativeWindow {
                Button {
                    LCAppSwitchManager.shared.close(dataUUID: app.id)
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Close \(app.name)")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                _ = LCAppSwitchManager.shared.switchTo(dataUUID: app.id)
            }
        }
        .swipeActions {
            if !app.isNativeWindow {
                Button(role: .destructive) { LCAppSwitchManager.shared.close(dataUUID: app.id) } label: { Label("Close", systemImage: "xmark") }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Double tap to switch to this app")
    }

    @ViewBuilder
    private func statusLabel(_ app: LCAppSwitchManager.RunningApp) -> some View {
        switch app.isProcessAlive {
        case .some(true): Text(app.isVisible ? "Running" : "Running in background")
        case .some(false): Text("Not running").foregroundStyle(.orange)
        case .none: Text("Separate window")
        }
    }
}
