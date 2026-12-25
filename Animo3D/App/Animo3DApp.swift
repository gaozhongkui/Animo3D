//
//  Animo3DApp.swift
//  Animo3D
//
//  Created by gaozhongkui on 2026/8/7.
//

import SwiftUI

@main
struct Animo3DApp: App {
    @State private var showMainView = false
    @Environment(\.scenePhase) private var scenePhase

    /// Analytics starts only if an explicit consent choice is already saved.
    init() {
        Track.start()
        Track.setDeviceTier()
        Track.setPro(ProStore.shared.isPro)
        // Either a cached catalog or the bundled pair lets Home open offline.
        _showMainView = State(initialValue: RemoteAssets.shared.state == .ready)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if showMainView {
                    RootTabView()
                    .transition(.opacity.combined(with: .scale(scale: 1.1)))
                } else {
                    SplashView(isActive: $showMainView)
                }
            }
            // Refresh the full catalog without blocking access to local content.
            .task { RemoteAssets.shared.start() }
            .onChange(of: scenePhase) { phase in
                if phase == .active {
                    Task { await ProStore.shared.refreshEntitlements() }
                }
            }
        }
    }
}
