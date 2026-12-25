//
//  PreviewPages.swift
//  Animo3D
//
//  Enlarged preview pages: characters can be rotated and zoomed, dances play full screen in real time, and either can be projected into AR with one tap.
//  Entered from the card's "expand" button.
//

import SwiftUI
import SceneKit
import Combine

/// The "expand" button in the card's corner.
struct ZoomButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.caption.weight(.bold)).foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(LivoTheme.charcoal.opacity(0.85), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A scene that can be rotated and zoomed (3D mode). Pinch to zoom, one finger to rotate.
struct SceneOrbitView: UIViewRepresentable {
    let controller: CharacterSceneController
    var animated: Bool = false

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = controller.scene
        v.backgroundColor = .clear
        v.allowsCameraControl = true          // Gesture rotation + two-finger zoom
        v.autoenablesDefaultLighting = true
        v.antialiasingMode = DeviceTier.antialiasing   // 4x MSAA is too heavy, so it is tiered by device
        v.rendersContinuously = animated
        v.isPlaying = animated
        v.preferredFramesPerSecond = 60
        if UIDevice.current.userInterfaceIdiom == .pad {
            v.contentScaleFactor = min(v.contentScaleFactor, 2.0)
        }
        if let cam = controller.cameraNode { v.pointOfView = cam }
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {
        if let cam = controller.cameraNode { v.pointOfView = cam }
    }
}

/// Shared shell for the preview pages: 3D/AR switch + close + title.
private struct PreviewShell: View {
    let name: String
    let character: String
    let dance: String?
    @Environment(\.dismiss) private var dismiss
    @StateObject private var stage = DancePerformer(owner: "PreviewShell")
    @ObservedObject private var pro = ProStore.shared
    @ObservedObject private var assets = RemoteAssets.shared
    @State private var arMode = false
    @State private var showPaywall = false
    @State private var didRequestPro = false
    @State private var loadAttempt = 0

    private var canPreview: Bool {
        let access = assets.proContentAccess
        if pro.characterLocked(character, in: access) { return false }
        if let dance, pro.danceLocked(dance, in: access) { return false }
        return true
    }

    var body: some View {
        ZStack(alignment: .top) {
            LivoTheme.silver.ignoresSafeArea()

            Group {
                if !canPreview {
                    Color.clear
                } else if arMode {
                    ARCharacterView(controller: stage.controller,
                                    onAttach: { stage.rebaseRetarget() },
                                    onRelocated: { stage.rebaseRetarget() })
                } else {
                    SceneOrbitView(controller: stage.controller, animated: stage.isAnimating)
                }
            }
            .id(arMode)
            .ignoresSafeArea()

            // Top: close + 3D/AR switch
            HStack {
                CircleButton(system: "xmark") { stage.stop(); dismiss() }
                Spacer()
                Picker("", selection: $arMode) { Text("3D").tag(false); Text("AR").tag(true) }
                    .pickerStyle(.segmented).frame(width: 120)
                    .disabled(!canPreview || !stage.isReady)
            }
            .padding(.horizontal, 16).padding(.top, 8)

            VStack {
                Spacer()
                VStack(spacing: 6) {
                    Text(name)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Text(arMode ? "Move your device to find a surface" : "Drag to rotate · pinch to zoom")
                        .font(.subheadline)
                        .foregroundStyle(Color.white)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(LivoTheme.charcoal.opacity(0.82), in: RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
                .allowsHitTesting(false)
            }
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
        }
        .overlay {
            if !canPreview {
                VStack(spacing: 16) {
                    ProLockBadge()
                    Button("Choose your Pro plan") { showPaywall = true }
                        .buttonStyle(LivoPrimaryButton())
                        .frame(maxWidth: 280)
                }
            } else if let failure = stage.loadFailure {
                AssetLoadingFailureView(
                    failure: failure,
                    closeTitle: "Close",
                    onRetry: { loadAttempt += 1 },
                    onClose: { dismiss() }
                )
            } else if !stage.isReady {
                StageLoadingHUD(
                    progress: assets.activeDownloadProgress,
                    onCancel: { dismiss() }
                )
            }
        }
        .task(id: "\(pro.isPro)-\(loadAttempt)") {
            guard canPreview else {
                stage.unload()
                if !didRequestPro {
                    didRequestPro = true
                    showPaywall = true
                }
                return
            }
            await stage.load(character: character, dance: dance)
        }
        .fullScreenCover(isPresented: $showPaywall, onDismiss: {
            if !canPreview { dismiss() }
        }) {
            PaywallView(onClose: { showPaywall = false }, source: "content_preview")
        }
        .onDisappear { stage.unload() }
    }
}

/// Enlarged character page (rotate and zoom + AR placement).
struct CharacterPreviewPage: View {
    let key: String
    let name: String
    var body: some View {
        PreviewShell(name: name, character: key, dance: nil)
    }
}

/// Enlarged dance page (full-screen live dancing, rotate and zoom + AR projection).
struct DancePreviewPage: View {
    let dance: String
    let name: String
    /// Who performs it. Defaults to the built-in character, which needs no download.
    var character: String = ""
    var body: some View {
        PreviewShell(
            name: name,
            character: character.isEmpty ? BuiltInAssets.characterId : character,
            dance: dance
        )
    }
}
