//
//  StaticARScreen.swift
//  Animo3D
//
//  The AR screen for a community model: place it, move it, record it, share it.
//
//  This is what "View in AR" opens now. It used to hand the file to `QLPreviewController`, Apple's
//  own AR Quick Look - which places a model well but is a closed surface: no way to add a shutter
//  button, and no access to its frames, so nothing could be recorded. The whole point of the
//  community feed is finding something worth filming, and that dead-ended at a preview.
//
//  Recording goes through the same `SceneViewRecorder` the dance stage uses, so a clip from here
//  and a clip from there are the same kind of artefact: same capture path, same burned-in
//  watermark, same place in My Works.
//

import ARKit
import SwiftUI

struct StaticARScreen: View {
    let url: URL
    let title: String

    @Environment(\.dismiss) private var dismiss
    @StateObject private var recorder = SceneViewRecorder()
    @StateObject private var holder = SceneHolder()
    @ObservedObject private var pro = ProStore.shared

    @State private var placed = false
    /// Read once, at init: writing the flag must not make the panel disappear mid-render.
    @State private var showCoach = !ARCoachView.hasBeenSeen
    /// True while Apple's scanning overlay owns the screen. Everything of the app's own hides -
    /// the overlay is full-screen, and two sets of instructions at once is worse than either.
    @State private var coaching = true
    @State private var loadFailed = false
    @State private var diagnostics: String?
    /// Set once the model has had every chance to appear. The diagnostics panel is shown only from
    /// that point, so a working session never sees it and a broken one explains itself.
    @State private var overdue = false
    @State private var trackingHint: String?
    /// Which way the model is being shown. AR by default; the turntable is one tap away, and works
    /// on devices and in situations where AR does not.
    @State private var mode: StaticViewMode = ARWorldTrackingConfiguration.isSupported ? .ar : .turntable
    @StateObject private var recordingOutput = RecordingOutput()
    @State private var showMiss = false
    @State private var missTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if mode == .ar {
                StaticARView(url: url,
                             onPlaced: { placed = true },
                             onPlacementMissed: { flashMiss() },
                             onTapped: { retireCoach() },
                             onCoaching: { coaching = $0 },
                             onTrackingHint: { trackingHint = $0 },
                             onLoadFailed: { loadFailed = true },
                             onDiagnostics: { diagnostics = $0 },
                             onBoneCount: { bones in
                                 // `bones` is the count *after* pruning, so this is a model that
                                 // genuinely needs more bones in one mesh than SceneKit will skin.
                                 // The turntable is no help - it is the same renderer - so hand
                                 // off to AR Quick Look, which is RealityKit and draws it.
                                 guard bones > ARPlacement.skinningBoneBudget else { return }
                                 ARQuickLookPresenter.shared.present(url: url, title: title)
                             },
                             holder: holder)
                    .ignoresSafeArea()
            } else {
                // A plain SCNView. See TurntableView for why it cannot be the ARSCNView.
                TurntableView(url: url,
                              onLoaded: { ok in placed = ok; loadFailed = !ok; coaching = false },
                              holder: holder)
                    .ignoresSafeArea()
            }

            // Own guidance only once Apple's is done: it covers scanning, this covers the tap.
            if mode == .ar && !placed && showCoach && !coaching {
                ARCoachView()
                    .transition(.opacity)
            }

            // Why tracking is unhealthy, when it is. Suppressed while the overlay is up, because
            // the overlay says the same things better.
            if let trackingHint, mode == .ar, !coaching, !placed {
                VStack {
                    Spacer()
                    Text(trackingHint)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(LivoTheme.charcoal.opacity(0.85)))
                        .padding(.horizontal, 32)
                        .padding(.bottom, 150)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            // Five seconds in with nothing placed. Two different audiences, so two different
            // messages: the user gets a sentence they can act on, and a debug build gets the
            // session state that made this diagnosable in the first place - bone counts, tracking
            // reason, plane count. That panel is developer text and has no business shipping.
            if overdue, !placed {
                VStack {
                    Spacer()
                    Text("Still looking for a surface - try moving the phone slowly across the floor")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(LivoTheme.charcoal.opacity(0.85)))
                        .padding(.horizontal, 28)
                        .padding(.bottom, 120)
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }

            #if DEBUG
            if overdue, !placed, let diagnostics {
                VStack {
                    Spacer()
                    Text(diagnostics)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.6)))
                        .padding(.bottom, 190)
                }
                .allowsHitTesting(false)
            }
            #endif

            if loadFailed {
                VStack(spacing: 10) {
                    Image(systemName: "cube.transparent")
                        .font(.system(size: 34))
                        .foregroundStyle(Color.white)
                    Text("This model could not be opened")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }
                .allowsHitTesting(false)
            }

            if showMiss {
                VStack {
                    Spacer()
                    Text("Point at the floor, then tap")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(LivoTheme.charcoal.opacity(0.85)))
                        .padding(.bottom, 190)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            VStack {
                HStack {
                    CircleButton(system: "xmark") {
                        if recorder.isRecording { stopRecording() }
                        dismiss()
                    }
                    // Also hidden under the scanning overlay, which draws its own full-screen UI.
                    .opacity(recorder.isRecording || coaching ? 0 : 1)
                    Spacer()
                    if ARWorldTrackingConfiguration.isSupported {
                        Picker("", selection: $mode) {
                            Text("3D").tag(StaticViewMode.turntable)
                            Text("AR").tag(StaticViewMode.ar)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 110)
                        .opacity(recorder.isRecording ? 0 : 1)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8)

                Spacer()

                // Always present, the way the dance stage's shutter is. It used to appear only
                // once `placed` was true, on the reasoning that filming an empty room is not worth
                // a button - which was wrong twice over: it makes the control vanish exactly when
                // placement is not working (no plane found, a room too dark, a community USDZ that
                // failed to open), leaving a screen with no shutter and no explanation for why;
                // and the user can see the viewfinder, so whether there is anything worth filming
                // is their call, not this screen's.
                recordButton
                    .padding(.bottom, 34)
            }
        }
        .recordingFeedback(output: recordingOutput)
        .onChange(of: pro.isPro) { isPro in
            if !isPro, recorder.isRecording { stopRecording() }
        }
        .task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            overdue = true
        }
        .onDisappear {
            missTask?.cancel()
            if recorder.isRecording { stopRecording() }
        }
    }

    private func stopRecording() {
        recorder.stop { result in
            Task { await recordingOutput.process(result) }
        }
    }

    private var recordButton: some View {
        Button {
            HapticManager.medium()
            if recorder.isRecording {
                stopRecording()
            } else if let view = holder.scnView {
                do {
                    try recorder.start(view: view, watermark: pro.isPro ? nil : "Livo 3D")
                } catch {
                    recordingOutput.reportRecordingError(error)
                }
            } else {
                recordingOutput.reportRecordingError(RecordingError.sceneUnavailable)
            }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 74, height: 74)
                if recordingOutput.isProcessing || recorder.isFinishing {
                    ProgressView().tint(.white)
                } else {
                    RoundedRectangle(cornerRadius: recorder.isRecording ? 7 : 30, style: .continuous)
                        .fill(LivoTheme.blue)
                        .frame(
                            width: recorder.isRecording ? 30 : 60,
                            height: recorder.isRecording ? 30 : 60
                        )
                }
            }
            .frame(width: 80, height: 80)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: recorder.isRecording)
        }
        .disabled(recordingOutput.isProcessing || recorder.isFinishing)
    }

    /// The panel is instruction, and one tap is proof it was read. It also does not come back in
    /// later sessions - `ARCoachView.hasBeenSeen` is per install.
    private func retireCoach() {
        ARCoachView.hasBeenSeen = true
        guard showCoach else { return }
        withAnimation(.easeOut(duration: 0.25)) { showCoach = false }
    }

    /// Say something when a tap found no floor. Silence was the previous answer, and it left the
    /// user tapping a screen that never responded.
    private func flashMiss() {
        HapticManager.light()
        missTask?.cancel()
        withAnimation(.easeIn(duration: 0.15)) { showMiss = true }
        missTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { showMiss = false }
        }
    }
}
