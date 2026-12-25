//
//  SplashView.swift
//  Animo3D
//
//  The launch screen, and the app's only loading state on a normal cold start.
//
//  It used to sit on a fixed 2.5s timer and then hand over to a home screen that showed its own
//  spinner while the catalog arrived - two waits in a row, the second one a system ProgressView on
//  flat grey. This holds here until the catalog is ready instead, so there is one loading moment,
//  it is on brand, and the home screen is already populated when it appears.
//
//  Cached launches bypass this view. A fresh launch leaves as soon as the catalog is usable:
//    - a maximum, so a dead network cannot trap anyone on the splash; the home screen's own
//      unavailable state takes over past that, because it is the one with a retry button
//    - a delay before any progress hint appears, so a normal launch never looks like it is waiting
//

import SwiftUI

struct SplashView: View {
    @Binding var isActive: Bool
    @ObservedObject private var remoteAssets = RemoteAssets.shared

    /// Longest we wait for the catalog before handing over regardless.
    private let maximumHold: TimeInterval = 6.0
    /// How long before admitting we are waiting on something.
    private let hintAfter: TimeInterval = 1.8

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false
    @State private var showHint = false

    var body: some View {
        ZStack {
            LivoTheme.stage.ignoresSafeArea()
            Circle()
                .fill(LivoTheme.blue.opacity(0.34))
                .frame(width: 300, height: 300)
                .blur(radius: 75)
                .scaleEffect(revealed || reduceMotion ? 1.15 : 0.65)

            VStack(spacing: 22) {
                LivoWordmark(animated: true, markColor: LivoTheme.ice)
                    .scaleEffect(1.65)
                    .frame(height: 64)
                    .foregroundStyle(.white)
                Text("Fill your space with dance")
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.86))
                    .offset(y: revealed || reduceMotion ? 0 : 8)
                    .opacity(revealed || reduceMotion ? 1 : 0)
            }
            .padding(.horizontal, 28)

            if showHint {
                VStack {
                    Spacer()
                    if reduceMotion {
                        ProgressView().tint(.white)
                    } else {
                        BrandShimmerBar()
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.48)) {
                revealed = true
            }
        }
        .task { await hold() }
    }

    /// Wait only while the catalog is unavailable, with a bounded network wait.
    private func hold() async {
        RemoteAssets.shared.start()          // idempotent; the app entry point also calls it

        let hintDeadline = Date().addingTimeInterval(hintAfter)
        let hardDeadline = Date().addingTimeInterval(maximumHold)

        while !Task.isCancelled {
            let now = Date()
            if now >= hintDeadline, !showHint {
                withAnimation(.easeIn(duration: 0.3)) { showHint = true }
            }
            let ready = remoteAssets.state == .ready
            if ready || now >= hardDeadline { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }

        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 0.2)) { isActive = true }
    }
}

#Preview {
    SplashView(isActive: .constant(false))
}
