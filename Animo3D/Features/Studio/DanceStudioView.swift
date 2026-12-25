//
//  DanceStudioView.swift
//  Animo3D
//
//  Dance Studio: Select Character + Select Dance -> Character starts dancing.
//  Character .scn and dance .json are both from the App bundle; the list is described by manifest.json (can be replaced with network downloads later).
//

import SwiftUI
import SceneKit
import Combine

/// Manage the current character + the dance being played.
struct DanceStudioView: View {
    var initialCharacter: String? = nil
    var initialDance: String? = nil
    var quickPerformance: ProContentAccess.FreePerformance? = nil
    @ObservedObject private var remoteAssets = RemoteAssets.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var stage = DancePerformer(owner: "DanceStage", groundEnabled: true)
    @StateObject private var recorder = SceneViewRecorder()
    @StateObject private var holder = SceneHolder()
    @StateObject private var music = MusicController()
    @StateObject private var localMusic = LocalMusicStore.shared
    @ObservedObject private var pro = ProStore.shared
    @State private var showPaywall = false
    @State private var pendingProAction: ProAction?
    @State private var didSetupInitial = false
    @State private var movie: DanceMovieRequest?
    @State private var movieFormat: DanceMovieFormat = .portrait

    private enum ProAction {
        case character(String)
        case dance(String)
        case initialSelection
        case perform
        case generate
        case record
    }

    private var contentAccess: ProContentAccess { remoteAssets.proContentAccess }

    enum Step: Int, CaseIterable { case character, dance, music, perform }
    @State private var step: Step = .character
    @State private var character = ""
    @State private var dance = ""
    @State private var selectedMusic: MusicTrack?
    @State private var arMode = false
    /// The placed AR container, and whether placement has happened. Effects hang off the container
    /// and the placement guidance comes down once it exists.
    @State private var arContainer: SCNNode?
    @State private var arPlaced = false
    /// Read once, at init, so the panel does not vanish mid-session the moment the flag is written.
    @State private var showCoach = !ARCoachView.hasBeenSeen
    /// True while Apple's scanning overlay owns the screen.
    @State private var arCoaching = false
    @State private var arTrackingHint: String?
    @State private var showPlacementMiss = false
    @State private var placementMissTask: Task<Void, Never>?
    @State private var shareURL: URL?
    @State private var showShare = false
    @StateObject private var recordingOutput = RecordingOutput()
    @State private var showAudioDoc = false
    @State private var pendingAudioURL: URL?
    @State private var musicImportTask: Task<Void, Never>?
    @State private var musicImportError: String?
    /// When the current take started, so `record_finished` can carry its length.
    @State private var recordStartedAt: Date?
    /// When Start Performance was pressed, so `stage_ready` can carry how long the user waited for
    /// the first frame. That wait is a download plus a scene build, and it is the one place this
    /// app can lose somebody who has already decided they want the video.
    @State private var performStartedAt: CFAbsoluteTime = 0
    /// When AR was entered, so `ar_plane_found` can say how long the room took.
    @State private var arEnteredAt: CFAbsoluteTime = 0
    @State private var loading = false      // Loading character/dance (model + animation parsing in background)
    @State private var preparationTask: Task<Void, Never>?
    @State private var stageWatchdog: Task<Void, Never>?
    @State private var vfx = DanceVFX()         // Stage VFX
    /// Effects default on where they are available at all - on low-end the row is hidden and
    /// installVFX() refuses, so this staying true there would be a selection nothing can act on.
    @State private var vfxOn = DeviceTier.allowsStageVFX
    @State private var vfxPreset = 0
    /// Which stage the performance happens on, remembered between sessions. Stored as the id
    /// rather than an index: a stage added or removed between versions would silently shift an
    /// index onto a different scene.
    @AppStorage("stage.id") private var stageID = CharacterSceneController.Stage.plaza.id
    @State private var showStagePicker = false
    @State private var selectedDanceCategory: String = "all"
    @State private var danceDisplayCount: Int = 12


    var body: some View {
        ZStack {
            // Bottom background layer, always static, eliminates white flashes
            Color(.systemBackground).ignoresSafeArea()

            if step == .perform {
                // Performance page: Fullscreen immersion, independent layout
                performStep
            } else if quickPerformance != nil && (!didSetupInitial || loading) {
                BrandLoading.ground
            } else {
                // Wizard page: Standard Header + Content + Footer structure
                VStack(spacing: 0) {
                    stepHeader
                        .padding(.top, 10)

                    // Content area: Use if/else to ensure stable View identity and prevent layout collapse
                    ZStack {
                        if step == .character {
                            characterStep
                        } else if step == .dance {
                            danceStep
                        } else {
                            musicStep
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Divider().padding(.horizontal)

                    if step == .dance || step == .music {
                        movieControls
                    }
                    bottomBar
                        .padding(.top, step == .character ? 12 : 4)
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        // Use one simple standard animation throughout and drop all the nested withAnimation calls
        .animation(.default, value: step)
        .overlay {
            if let failure = stage.loadFailure {
                AssetLoadingFailureView(
                    failure: failure,
                    onRetry: retryPreparation,
                    onClose: cancelPreparation
                )
            } else if loading {
                StageLoadingHUD(
                    progress: remoteAssets.activeDownloadProgress,
                    onCancel: cancelPreparation
                )
            } else if recordingOutput.isProcessing || recorder.isFinishing {
                ExportingHUD(progress: recordingOutput.progress)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)   // It ships its own unified back/close button
        .sheet(isPresented: $showShare) { if let url = shareURL { ShareSheet(items: [url]) } }
        .fullScreenCover(item: $movie, onDismiss: resumeAfterMovie) { request in
            DanceMovieView(request: request)
        }
        .fullScreenCover(isPresented: $showStagePicker) {
            StagePickerView(selection: $stageID,
                            onPick: { id in applyStage(id); showStagePicker = false },
                            onClose: { showStagePicker = false })
        }
        // Recording used to end on a bare share sheet, with nothing saying the clip had been kept.
        .recordingFeedback(output: recordingOutput)
        .fullScreenCover(isPresented: $showPaywall, onDismiss: resumeProAction) {
            PaywallView(onClose: { showPaywall = false }, source: "studio_content")
        }
        .musicImportFeedback(message: $musicImportError)
        .sheet(isPresented: $showAudioDoc, onDismiss: importSelectedAudio) {
            AudioDoc(
                onPick: { url in
                    pendingAudioURL = url
                    showAudioDoc = false
                },
                onCancel: { showAudioDoc = false }
            )
        }
        .onAppear(perform: setupInitial)
        // Music should only play during "Select Music (audition)" and "Performance": stop it if navigating back to the first two steps,
        // to avoid writing music.stop() at every jump point and potentially missing a path.
        .onChange(of: arMode) { _ in
            arContainer = nil
            arPlaced = false
            arCoaching = false
            vfx.remove()
        }
        .onChange(of: step) { s in
            if s != .music { musicImportTask?.cancel() }
            if s == .character || s == .dance { music.stop() }
            // The four-step wizard is the activation funnel. One event with the step as a
            // parameter, so it reads in order rather than as four counts nobody can line up.
            Track.log(.studioStep, ["step": String(describing: s)])
            // Parse the model while the user is still browsing dances and music. By the time they
            // press Start Performance the scene is already built, so the button has nothing to wait on.
            if s == .dance || s == .music { stage.prewarm(character: character) }
        }
        .onChange(of: dance) { d in
            // The grid only shows pre-rendered art; pull the full take now.
            if !loading { stage.prewarm(dance: d) }
        }
        .onChange(of: pro.isPro) { isPro in
            if !isPro {
                if recorder.isRecording { stopRecording() }
                stage.controller.stage = CharacterSceneController.Stage.plaza
                if pro.characterLocked(character, in: contentAccess)
                    || pro.danceLocked(dance, in: contentAccess) {
                    music.stop()
                    stage.pause()
                }
            } else if step == .perform, movie == nil, !recorder.isRecording {
                stage.resume()
                if let selectedMusic { music.play(selectedMusic) }
                applyStage(stageID)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active && recorder.isRecording { stopRecording() }
            if phase == .active, movie == nil,
               !pro.characterLocked(character, in: contentAccess),
               !pro.danceLocked(dance, in: contentAccess) {
                stage.resume()
            } else {
                stage.pause()
            }
        }
        .onDisappear {
            if movie != nil && step == .perform { return }
            pendingAudioURL = nil
            musicImportTask?.cancel()
            musicImportTask = nil
            musicImportError = nil
            preparationTask?.cancel()
            stageWatchdog?.cancel()
            loading = false
            if recorder.isRecording { stopRecording() }
            music.stop(); vfx.remove(); stage.unload()
            // Leaving before performing is the drop-off. Step counts alone cannot separate "went
            // back a step" from "gave up here"; this can.
            if step != .perform && movie == nil { Track.log(.studioAbandoned, ["step": String(describing: step)]) }
        }
        .trackScreen("Studio_\(String(describing: step))")
    }

    // MARK: Step header (progress)
    private var stepHeader: some View {
        let titles: [LocalizedStringKey] = ["Select Character", "Select Dance", "Select Music", "Start Performance"]
        return VStack(spacing: 16) {
            HStack(spacing: 20) {
                circleButton(step == .character ? "xmark" : "chevron.left") { back() }

                VStack(alignment: .leading, spacing: 2) {
                    Text(titles[step.rawValue])
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text(String(format: L("Step %lld of 4"), step.rawValue + 1))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Progress ring or minimalist progress bar
                HStack(spacing: 4) {
                    ForEach(0..<4) { i in
                        Capsule()
                            .fill(i <= step.rawValue ? Color.accentColor : Color.accentColor.opacity(0.2))
                            .frame(width: i == step.rawValue ? 20 : 8, height: 4)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
    }

    private func circleButton(_ system: String, action: @escaping () -> Void) -> some View {
        CircleButton(system: system, action: action)
    }

    private func back() {
        switch step {
        case .character: dismiss()          // Back from first step = exit studio
        case .dance:     step = .character
        case .music:     step = .dance
        case .perform:                      // Back from performance page = return directly to home, don't return to music selection
            if recorder.isRecording { stopRecording() }
            music.stop(); vfx.remove()
            dismiss()
        }
    }

    // MARK: Step 1 - select character
    private var characterStep: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 16)], spacing: 16) {
                ForEach(Array(remoteAssets.characters.enumerated()), id: \.element.id) { i, c in
                    let isSelected = character == c.id
                    VStack(alignment: .leading, spacing: 10) {
                        ZStack(alignment: .bottomLeading) {
                            // Selected the same way a dance card is - lifted and glowing in its own
                            // stage colour - so the two steps of the same flow do not each have
                            // their own idea of what "chosen" looks like.
                            CharacterThumbView(characterKey: c.id, style: i)
                                .aspectRatio(3.0/4.0, contentMode: .fill)
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .stroke(isSelected ? CardBackdrop.accent(for: i).opacity(0.95)
                                                           : .white.opacity(0.12),
                                                lineWidth: isSelected ? 2.5 : 0.5)
                                )
                                .shadow(color: isSelected ? CardBackdrop.accent(for: i).opacity(0.4)
                                                          : .black.opacity(0.25),
                                        radius: isSelected ? 15 : 8, x: 0, y: isSelected ? 8 : 4)
                                .scaleEffect(isSelected ? 1.04 : 1)
                                .animation(.spring(response: 0.32, dampingFraction: 0.7), value: isSelected)

                            LinearGradient(colors: [.clear, .black.opacity(0.28)],
                                           startPoint: .init(x: 0.5, y: 0.6), endPoint: .bottom)
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                            if pro.characterLocked(c.id, in: contentAccess) {
                                ProLockBadge()
                                    .padding(12)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            }
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.white, Color.accentColor)
                                    .font(.title2)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            }
                        }

                        Text(c.name)
                            .font(.system(size: 15, weight: .bold))
                            .padding(.horizontal, 4)
                    }
                    .onTapGesture {
                        HapticManager.light()
                        chooseCharacter(c.id)
                    }
                }
            }
            // Top padding is not decoration: a card's selection stroke, its shadow and (on the
            // dance grid) its 1.03 scale all extend past its own bounds, and with the grid flush
            // against the scroll view's top edge the first row had all three clipped off.
            .padding(.horizontal).padding(.top, 12).padding(.bottom, 20)
        }
    }

    /// Who performs the live preview on the selected card: the chosen character, or the built-in
    /// one before a choice has been made.
    private var previewCharacter: String {
        character.isEmpty ? BuiltInAssets.characterId : character
    }

    /// Subtitle for a dance card: how long the take actually runs.
    ///
    /// This used to read "128 BPM · House", made up from `key.hashValue`. Two problems. It was
    /// invented data presented as fact - nothing in the catalog knows a dance's BPM or genre. And
    /// `hashValue` is seeded per process in Swift, so the comment claiming it was deterministic was
    /// wrong: every launch gave the same dance a different tempo and a different genre. The index
    /// carries the real duration, so show that.
    private func danceMeta(_ d: DanceItem) -> String {
        guard let seconds = d.duration, seconds > 0 else { return "Ready to dance" }
        let s = Int(seconds.rounded())
        return s < 60 ? "\(s)s" : String(format: "%d:%02d", s / 60, s % 60)
    }

    private var filteredDances: [DanceItem] {
        if selectedDanceCategory == "all" {
            return remoteAssets.dances
        } else {
            return remoteAssets.dances.filter { d in
                d.categories?.contains(selectedDanceCategory) ?? false
            }
        }
    }

    private var displayedDances: [DanceItem] {
        Array(filteredDances.prefix(danceDisplayCount))
    }

    private var danceCategoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryPill(id: "all", label: "All")
                ForEach(remoteAssets.danceCategories) { cat in
                    categoryPill(id: cat.id, label: cat.name)
                }
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 6)
    }

    private func categoryPill(id: String, label: String) -> some View {
        let isSelected = selectedDanceCategory == id
        return Text(NSLocalizedString(label, comment: label))
            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? .white : .primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(isSelected ? Color.accentColor : Color(.tertiarySystemFill))
            )
            .onTapGesture {
                HapticManager.light()
                withAnimation(.default) {
                    selectedDanceCategory = id
                    danceDisplayCount = 12
                }
            }
    }

    // MARK: Step 2 - select dance (cards are pre-rendered art, see DanceThumb)
    private var danceStep: some View {
        VStack(spacing: 0) {
            if !remoteAssets.danceCategories.isEmpty {
                danceCategoryPicker
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 16)], spacing: 16) {
                    ForEach(Array(displayedDances.enumerated()), id: \.element.id) { i, d in
                        let isSelected = dance == d.id
                        VStack(alignment: .leading, spacing: 10) {
                            ZStack(alignment: .bottomLeading) {
                                Group {
                                    if isSelected && DeviceTier.allowsLiveDanceCards {
                                        // The same aspect the static card carries, and for the same
                                        // reason: `CardBackdrop` is a GeometryReader and `LiveDanceView`
                                        // is a UIViewRepresentable, so neither offers an intrinsic
                                        // height. Without this the selected cell collapsed to a sliver
                                        // and the live dance read as "selection stopped the card".
                                        CardBackdrop(style: i)
                                            .overlay(LiveDanceView(character: previewCharacter, dance: d.id,
                                                                   accent: CardBackdrop.accent(for: i)))
                                            .aspectRatio(3.0/4.0, contentMode: .fill)
                                    } else {
                                        DanceCardView(character: previewCharacter, dance: d.id, style: i,
                                                      animated: true)
                                            .aspectRatio(3.0/4.0, contentMode: .fill)
                                    }
                                }
                                .background(Color(.secondarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .stroke(isSelected ? CardBackdrop.accent(for: i).opacity(0.95)
                                                           : .white.opacity(0.12),
                                                lineWidth: isSelected ? 2.5 : 0.5)
                                )
                                // Selection reads as stage light, not as a form control: the card lifts
                                // and glows, in its own accent rather than the system blue.
                                .shadow(color: isSelected ? CardBackdrop.accent(for: i).opacity(0.4)
                                                          : .black.opacity(0.25),
                                        radius: isSelected ? 15 : 8, x: 0, y: isSelected ? 8 : 4)
                                .scaleEffect(isSelected ? 1.04 : 1)
                                .animation(.spring(response: 0.32, dampingFraction: 0.7), value: isSelected)

                                // Light, and low: `CardBackdrop` already ends in a darkened floor, so
                                // this only has to cover the live preview, which brings its own
                                // lighting. Heavier than this and it crushed the render's lower half
                                // twice over - once in the backdrop, once here.
                                LinearGradient(colors: [.clear, .black.opacity(0.32)],
                                               startPoint: .init(x: 0.5, y: 0.55), endPoint: .bottom)
                                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    // Two lines: "Booty Hip Hop Dance" and "Dancing Maraschino Step" do
                                    // not fit on one at this size, and a truncated dance name is the
                                    // one thing on this card the user is actually reading.
                                    Text(d.name)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.85)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(danceMeta(d)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.85))
                                }
                                .padding(12)

                                if pro.danceLocked(d.id, in: contentAccess) {
                                    ProLockBadge()
                                        .padding(12)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                }
                            }
                        }
                        .onTapGesture {
                            HapticManager.light()
                            chooseDance(d.id)
                        }
                        .onAppear {
                            // Infinite scroll batching: append 12 more cards when near the bottom
                            if i >= displayedDances.count - 4 && displayedDances.count < filteredDances.count {
                                danceDisplayCount = min(danceDisplayCount + 12, filteredDances.count)
                            }
                        }
                    }
                }
                // Top padding is not decoration: a card's selection stroke, its shadow and (on the
                // dance grid) its 1.03 scale all extend past its own bounds, and with the grid flush
                // against the scroll view's top edge the first row had all three clipped off.
                .padding(.horizontal).padding(.top, 12).padding(.bottom, 20)
            }
        }
    }

    // MARK: Step 3 - select music
    private var musicStep: some View {
        ScrollView {
            VStack(spacing: 10) {
                musicRow(title: "No Music", system: "speaker.slash", selected: selectedMusic == nil) {
                    selectedMusic = nil; music.stop()
                    Track.log(.musicSelected, ["music": "none"])
                }
                if !MusicTrack.presets.isEmpty {
                    sectionLabel("Presets")
                    ForEach(MusicTrack.presets) { t in trackRow(t) }
                }
                sectionLabel("Local Music")
                Button { showAudioDoc = true } label: {
                    if localMusic.isImporting {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12)
                            .accessibilityLabel(Text("Loading…"))
                    } else {
                        musicRowLabel(title: "Import from File", system: "plus.circle.fill", selected: false, tint: .accentColor)
                    }
                }
                .buttonStyle(.plain)
                .disabled(localMusic.isImporting)
                ForEach(localMusic.tracks) { t in trackRow(t) }
            }
            .padding(.horizontal).padding(.bottom, 12)
        }
    }

    private func importSelectedAudio() {
        guard let url = pendingAudioURL else { return }
        pendingAudioURL = nil
        guard step == .music else { return }
        musicImportError = nil
        musicImportTask = Task {
            do {
                let track = try await localMusic.importFile(from: url)
                if !Task.isCancelled { select(music: track) }
            } catch {
                if !Task.isCancelled { musicImportError = MusicImportError.message(for: error) }
            }
            musicImportTask = nil
        }
    }

    private func trackRow(_ t: MusicTrack) -> some View {
        musicRow(title: LocalizedStringKey(t.name), system: "music.note", selected: selectedMusic?.id == t.id) {
            select(music: t)
        }
    }
    private func sectionLabel(_ s: LocalizedStringKey) -> some View {
        Text(s).font(.caption).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6).padding(.leading, 4)
    }
    private func musicRow(title: LocalizedStringKey, system: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { musicRowLabel(title: title, system: system, selected: selected, tint: .accentColor) }
            .buttonStyle(.plain)
    }
    private func musicRowLabel(title: LocalizedStringKey, system: String, selected: Bool, tint: Color) -> some View {
        HStack(spacing: 16) {
            Image(systemName: system)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(selected ? .white : tint)
                .frame(width: 44, height: 44)
                .background(selected ? tint : Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(title)
                .font(.system(size: 16, weight: selected ? .bold : .medium))
                .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.8))

            Spacer()

            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(tint)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(selected ? tint.opacity(0.08) : Color.clear)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(selected ? tint : Color.clear, lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(selected ? 0.05 : 0), radius: 5, y: 2)
    }

    // MARK: Step 4 - perform
    /// The coaching panel goes away on the user's first tap - hit or miss - and does not come back
    /// in later sessions. A tap is proof the instruction was read; leaving the panel up until
    /// placement succeeds meant it stayed longest exactly when placement was failing.
    private func retireCoach() {
        ARCoachView.hasBeenSeen = true
        guard showCoach else { return }
        withAnimation(.easeOut(duration: 0.25)) { showCoach = false }
    }

    private var performStep: some View {
        ZStack {
            Group {
                if arMode {
                    ARCharacterView(controller: stage.controller,
                                    onAttach: { stage.rebaseRetarget(); stageDidRender() },
                                    onPlaced: { node in
                                        arContainer = node
                                        arPlaced = true
                                        Track.log(.arPlaced, ["character": character, "dance": dance,
                                                              "ms": arEnteredAt > 0 ? Track.ms(since: arEnteredAt) : 0])
                                        retireCoach()
                                        installVFX()      // effects only exist once there is somewhere to put them
                                    },
                                    onPlacementMissed: {
                                        retireCoach(); flashPlacementMiss()
                                        Track.log(.arPlaceMissed, ["character": character])
                                    },
                                    onRelocated: { stage.rebaseRetarget() },
                                    onCoaching: { arCoaching = $0 },
                                    onTrackingHint: { arTrackingHint = $0 },
                                    holder: holder)
                } else {
                    CharacterSceneView(controller: stage.controller,
                                       onAttach: { stage.rebaseRetarget() },
                                       onFirstFrame: { stageDidRender() },
                                       holder: holder)
                }
            }
            .id(arMode)
            .ignoresSafeArea()

            // Placement guidance, up only until the character is standing. The condition used to be
            // just `arMode`, so this panel sat over the camera feed for the whole session.
            // Own guidance only once Apple's is done: the overlay covers scanning, this covers
            // the tap that places the character.
            if arMode && !arPlaced && showCoach && !arCoaching {
                ARCoachView()
                    .transition(.opacity)
            }

            if let arTrackingHint, arMode, !arPlaced, !arCoaching {
                VStack {
                    Spacer()
                    Text(arTrackingHint)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(.black.opacity(0.55)))
                        .padding(.horizontal, 32)
                        .padding(.bottom, 190)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            // A tap that found no floor used to do nothing at all except print to the console. This
            // is the answer to it: brief, centred low so it does not cover the reticle.
            if arMode && showPlacementMiss {
                VStack {
                    Spacer()
                    Text("Point at the floor, then tap")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(.black.opacity(0.55)))
                        .padding(.bottom, 190)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            VStack(spacing: 0) {
                HStack {
                    circleButton("chevron.left") { back() }
                        .opacity(recorder.isRecording ? 0 : 1) // 录制时纯净淡出
                    if !arMode && !recorder.isRecording {
                        circleButton("film.stack") { generateVideo() }
                            .accessibilityLabel(Text("Generate Video"))
                            .disabled(recorder.isFinishing || recordingOutput.isProcessing)
                    }
                    if quickPerformance != nil && !arMode && !recorder.isRecording {
                        circleButton("music.note") {
                            HapticManager.selection()
                            cancelPreparation()
                        }
                        .accessibilityLabel(Text("Select Music"))
                    }
                    Spacer()

                    if recorder.isRecording {
                        // 🎥 录制中动态时间码：增加导演创作的仪式感
                        HStack(spacing: 6) {
                            Circle().fill(.red).frame(width: 8, height: 8)
                                .opacity(Int(CFAbsoluteTimeGetCurrent() * 2) % 2 == 0 ? 1 : 0.2) // 模拟 REC 闪烁

                            if let started = recordStartedAt {
                                Text(started, style: .timer)
                                    .font(.system(.subheadline, design: .monospaced).bold())
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.black.opacity(0.4), in: Capsule())
                        .transition(.move(edge: .top).combined(with: .opacity))
                    } else {
                        Picker("", selection: $arMode) { Text("Screen").tag(false); Text("AR").tag(true) }
                            .pickerStyle(.segmented).frame(width: 120)
                            .onChange(of: arMode) { on in
                                if on {
                                    arEnteredAt = CFAbsoluteTimeGetCurrent()
                                    Track.log(.arEntered, ["character": character, "dance": dance])
                                } else if arEnteredAt > 0 {
                                    Track.log(.arAbandoned, ["placed": arPlaced ? "yes" : "no",
                                                             "seconds": Int(CFAbsoluteTimeGetCurrent() - arEnteredAt)])
                                    arEnteredAt = 0
                                }
                            }
                    }
                }
                .padding(.horizontal, 12).padding(.top, 6)

                Spacer()

                VStack(spacing: 14) {
                    if !arMode {
                        stageButton
                            .opacity(recorder.isRecording ? 0 : 1)
                            .allowsHitTesting(!recorder.isRecording)
                    }
                    if DeviceTier.allowsStageVFX {
                        vfxBar
                            .opacity(recorder.isRecording ? 0 : 1)
                    }

                    recordButton.padding(.top, 2)
                }
                .padding(.top, 26).padding(.bottom, 26)
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(colors: [.clear, .black.opacity(0.55)],
                                   startPoint: .top, endPoint: .bottom)
                        .allowsHitTesting(false)
                        .ignoresSafeArea(edges: .bottom)
                )
            }
        }
    }

    /// One button, naming the stage in use, that opens the page of them.
    ///
    /// This was a row of chips while there were two stages to choose between. The catalogue can
    /// serve any number of them now, and a picture of each is most of what tells someone what they
    /// are picking - neither fits on a pill at the bottom of a screen with a dancer on it.
    private var stageLabel: Text {
        let name = stageName
        return CharacterSceneController.Stage.all.contains { $0.name == name }
            ? Text(LocalizedStringKey(name))
            : Text(name)
    }

    private var stageButton: some View {
        HStack {
            Button {
                HapticManager.light()
                showStagePicker = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "photo.on.rectangle.angled").font(.caption2)
                    // A built-in stage is named in the app's own words and a user's picture is
                    // named in theirs, so only the former is looked up.
                    stageLabel.font(.footnote.weight(.medium)).lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold)).opacity(0.7)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background { Color.clear.background(.ultraThinMaterial) }
                .clipShape(Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 0.5))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.horizontal, 16)
    }

    /// The stage actually used, which is the chosen one only while the user is entitled to it.
    ///
    /// A subscription can end while a choice made under it is still saved, and the saved id would
    /// otherwise keep serving a Pro stage to someone who no longer has Pro. Checked here rather
    /// than cleared at the moment the entitlement drops: the choice is worth keeping, so it comes
    /// back by itself if they subscribe again.
    private var effectiveStageID: String {
        ProStore.shared.isPro ? stageID : CharacterSceneController.Stage.plaza.id
    }

    /// What to call the stage in use. A downloaded one is named by the catalogue and an imported one
    /// by whoever imported it, so this is not a lookup into anything the app ships.
    private var stageName: String {
        let id = effectiveStageID
        if let built = CharacterSceneController.Stage.all.first(where: { $0.id == id }) {
            return built.name
        }
        if let mine = StageLibrary.shared.userStages.first(where: { $0.id == id }) { return mine.name }
        if let item = RemoteAssets.shared.stage(id) { return item.name }
        return CharacterSceneController.Stage.plaza.name
    }

    /// Building a stage may have to fetch and decode a sky, so the scene changes when it is ready
    /// rather than when the tap happened. The picker closes either way.
    private func applyStage(_ id: String) {
        stageID = id
        Track.log(.stageSelected, ["stage": id])
        let target = effectiveStageID
        Task {
            let specification = await StageLibrary.shared.spec(for: target)
            guard target == effectiveStageID else { return }
            stage.controller.stage = specification
        }
    }

    private var vfxBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                vfxChip(title: "Off", icon: "nosign", on: !vfxOn) { vfxOn = false; installVFX() }
                ForEach(Array(VFXPreset.all.enumerated()), id: \.offset) { i, p in
                    vfxChip(title: LocalizedStringKey(p.name), icon: "sparkles", on: vfxOn && vfxPreset == i) {
                        vfxOn = true; vfxPreset = i; installVFX()
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func vfxChip(title: LocalizedStringKey, icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.caption2)
                Text(title).font(.footnote.weight(.medium))
            }
            .foregroundStyle(on ? Color.black : Color.white)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background {
                if on {
                    Color.white
                } else {
                    Color.clear.background(.ultraThinMaterial)
                }
            }
            .clipShape(Capsule())
            .overlay(Capsule().stroke(.white.opacity(on ? 0 : 0.25), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    private var waitingForPlacement: Bool {
        arMode && !arPlaced && !recorder.isRecording
    }

    private func startRecording() {
        guard !waitingForPlacement, requireCurrentAccess(for: .record) else { return }
        if !pro.isPro { stage.controller.stage = CharacterSceneController.Stage.plaza }
        guard let view = holder.scnView else {
            recordingOutput.reportRecordingError(RecordingError.sceneUnavailable)
            return
        }
        do {
            try recorder.start(
                view: view,
                watermark: pro.isPro ? nil : "Livo 3D",
                audioPosition: { [music] in music.playbackTime }
            )
            recordStartedAt = Date()
            Track.log(.recordStarted, [
                "character": character,
                "dance": dance,
                "mode": arMode ? "ar" : "screen",
                "plan": pro.isPro ? "pro" : "free"
            ])
        } catch {
            recordingOutput.reportRecordingError(error)
        }
    }

    private func stopRecording() {
        let seconds = recordStartedAt.map { Int(Date().timeIntervalSince($0)) } ?? 0
        recordStartedAt = nil
        let audio = selectedMusic?.url
        let startOffset = recorder.audioStartOffset
        recorder.stop { result in
            let succeeded: Bool
            if case .success = result { succeeded = true } else { succeeded = false }
            Track.log(.recordFinished, [
                "character": character,
                "dance": dance,
                "mode": arMode ? "ar" : "screen",
                "seconds": seconds,
                "ok": succeeded ? "yes" : "no"
            ])
            Task { await recordingOutput.process(result, audio: audio, startOffset: startOffset) }
        }
    }

    private var recordButton: some View {
        Button {
            HapticManager.medium()
            if recorder.isRecording {
                stopRecording()
            } else {
                startRecording()
            }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 74, height: 74)
                if recordingOutput.isProcessing || recorder.isFinishing {
                    ProgressView().tint(.white)
                } else {
                    RoundedRectangle(cornerRadius: recorder.isRecording ? 7 : 30, style: .continuous)
                        .fill(Color.red)
                        .frame(width: recorder.isRecording ? 30 : 60,
                               height: recorder.isRecording ? 30 : 60)
                }
            }
            .frame(width: 80, height: 80)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: recorder.isRecording)
        }
        .disabled(recordingOutput.isProcessing || recorder.isFinishing || waitingForPlacement)
        .opacity(waitingForPlacement ? 0.45 : 1)
        .onChange(of: recorder.isRecording) { recording in
            // The camera move runs the whole time now, in preview as well as in the recording, so
            // the user is not surprised by motion that only appears in the exported clip. All this
            // does is restart the swing from the current framing when a take begins, so a recording
            // opens on the shot rather than halfway through a drift.
            if recording { stage.controller.resetCameraMove() }
        }
    }

    // MARK: Bottom primary button
    private var movieControls: some View {
        HStack(spacing: 16) {
            Button(action: generateVideo) {
                Label("Generate Video", systemImage: "film.stack.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityIdentifier("studio.generateVideo")
            DanceMovieFormatMenu(selection: $movieFormat)
        }
        .disabled(!nextEnabled || localMusic.isImporting)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private func generateVideo() {
        guard !loading, !arMode, !recorder.isRecording, movie == nil,
              requireCurrentAccess(for: .generate) else { return }
        let categories = remoteAssets.dance(dance)?.categories ?? []
        let track = step == .dance ? MusicTrack.soundtrack(for: categories) : selectedMusic
        music.stop()
        if step == .perform {
            vfx.remove()
            stage.pause()
        }
        HapticManager.medium()
        movie = DanceMovieRequest(
            character: character,
            dance: dance,
            music: track,
            stageID: effectiveStageID,
            format: movieFormat
        )
    }

    private func resumeAfterMovie() {
        guard step == .perform, scenePhase == .active,
              requireCurrentAccess(for: .perform) else { return }
        stage.resume()
        installVFX()
        if let selectedMusic { music.play(selectedMusic) }
    }

    private var bottomBar: some View {
        Button(action: next) {
            HStack(spacing: 8) {
                Text(loading ? "Preparing assets…" : (step == .music ? "Start Performance" : "Next"))
                if !loading {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .bold))
                }
            }
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background {
                if nextEnabled {
                    LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.8)], startPoint: .leading, endPoint: .trailing)
                } else {
                    Color(.systemGray4)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: nextEnabled ? Color.accentColor.opacity(0.3) : .clear, radius: 10, y: 5)
        }
        .disabled(!nextEnabled)
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    private var nextEnabled: Bool {
        if loading { return false }
        switch step {
        case .character: return !character.isEmpty
        case .dance:     return !dance.isEmpty
        default:         return true
        }
    }

    /// Show the "point at the floor" hint for a moment. Retapping restarts the timer rather than
    /// stacking hints.
    private func flashPlacementMiss() {
        HapticManager.light()
        placementMissTask?.cancel()
        withAnimation(.easeIn(duration: 0.15)) { showPlacementMiss = true }
        placementMissTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { showPlacementMiss = false }
        }
    }

    // MARK: Logic
    private func requestPro(_ action: ProAction, kind: String, id: String) {
        Track.log(.lockedItemTapped, ["kind": kind, "id": id, "source": "studio"])
        pendingProAction = action
        showPaywall = true
    }

    private func chooseCharacter(_ id: String) {
        guard remoteAssets.characters.contains(where: { $0.id == id }) else { return }
        guard !pro.characterLocked(id, in: contentAccess) else {
            requestPro(.character(id), kind: "character", id: id)
            return
        }
        character = id
        Track.log(.characterSelected, ["character": id])
    }

    private func chooseDance(_ id: String) {
        guard remoteAssets.dances.contains(where: { $0.id == id }) else { return }
        guard !pro.danceLocked(id, in: contentAccess) else {
            requestPro(.dance(id), kind: "dance", id: id)
            return
        }
        dance = id
        Track.log(.danceSelected, ["dance": id, "character": character])
    }

    private func requireCurrentAccess(for action: ProAction) -> Bool {
        guard !character.isEmpty, !dance.isEmpty else { return false }
        guard remoteAssets.characters.contains(where: { $0.id == character }),
              remoteAssets.dances.contains(where: { $0.id == dance }) else { return false }
        if pro.characterLocked(character, in: contentAccess) {
            requestPro(action, kind: "character", id: character)
            return false
        }
        if pro.danceLocked(dance, in: contentAccess) {
            requestPro(action, kind: "dance", id: dance)
            return false
        }
        return true
    }

    private func resumeProAction() {
        guard let action = pendingProAction else { return }
        pendingProAction = nil
        // Closing or cancelling a purchase must never change the current free selection.
        guard pro.isPro else { return }
        switch action {
        case .character(let id): chooseCharacter(id)
        case .dance(let id): chooseDance(id)
        case .initialSelection: applyInitialSelection()
        case .perform: startPerform()
        case .generate: generateVideo()
        case .record:
            stage.resume()
            if let selectedMusic { music.play(selectedMusic) }
            startRecording()
        }
    }

    private func setupInitial() {
        guard !didSetupInitial else { return }
        didSetupInitial = true
        // The catalog may have refreshed while the full-screen cover was opening.
        if let quickPerformance, quickPerformance == contentAccess.freePerformance {
            character = quickPerformance.characterID
            dance = quickPerformance.danceID
            selectedMusic = MusicTrack.performancePreset
            startPerform()
            return
        }
        applyInitialSelection()
    }

    private func applyInitialSelection() {
        if let id = initialCharacter, remoteAssets.characters.contains(where: { $0.id == id }) {
            guard !pro.characterLocked(id, in: contentAccess) else {
                requestPro(.initialSelection, kind: "character", id: id)
                return
            }
            character = id
        }
        if let id = initialDance, remoteAssets.dances.contains(where: { $0.id == id }) {
            guard !pro.danceLocked(id, in: contentAccess) else {
                requestPro(.initialSelection, kind: "dance", id: id)
                return
            }
            dance = id
        }
        if !character.isEmpty && !dance.isEmpty {
            step = .music
        } else if !character.isEmpty && initialCharacter != nil {
            step = .dance
            ensureDefaultDance()
        }
    }

    /// When entering dance selection, if none is selected, default to the first one.
    private func ensureDefaultDance() {
        guard dance.isEmpty else { return }
        // Prefer the bundled dance: it plays with no network at all.
        dance = contentAccess.freeDanceIDs.first
            ?? remoteAssets.dances.first { !pro.danceLocked($0.id, in: contentAccess) }?.id ?? ""
    }

    private func next() {
        HapticManager.medium()
        switch step {
        case .character:
            if pro.characterLocked(character, in: contentAccess) {
                requestPro(.character(character), kind: "character", id: character)
                return
            }
            // If the user entered the studio by picking a specific dance, skip the dance selection step
            if !dance.isEmpty && initialDance != nil {
                step = .music
            } else {
                step = .dance
                ensureDefaultDance()
            }
        case .dance:
            if pro.danceLocked(dance, in: contentAccess) {
                requestPro(.dance(dance), kind: "dance", id: dance)
                return
            }
            step = .music
        case .music:     startPerform()
        case .perform:   break
        }
    }

    private func startPerform() {
        guard !loading, requireCurrentAccess(for: .perform) else { return }
        loading = true
        performStartedAt = CFAbsoluteTimeGetCurrent()
        let ch = character, dc = dance
        preparationTask = Task {
            guard await stage.load(character: ch, dance: dc) else {
                if !Task.isCancelled { loading = false }
                return
            }
            guard !Task.isCancelled else { return }
            // Before .perform, so the scene is built once in the stage the user last chose rather
            // than built as the daylight one and then rebuilt.
            let specification = await StageLibrary.shared.spec(for: effectiveStageID)
            guard !Task.isCancelled else { return }
            guard requireCurrentAccess(for: .perform) else { loading = false; return }
            stage.controller.stage = pro.isPro ? specification : CharacterSceneController.Stage.plaza
            if let m = selectedMusic { music.play(m) } else { music.stop() }
            Track.log(.performanceStarted, [
                "character": ch,
                "dance": dc,
                "music": AnalyticsEventParameters.musicIdentifier(selectedMusic?.id),
                "mode": arMode ? "ar" : "screen"
            ])
            step = .perform
            installVFX()
            // The mask deliberately stays up past this point. Switching to .perform is when the
            // SCNView is first built - floor, reflection, shadow map, stage rig and particles all
            // assembled synchronously - and the first frame still has to reach the screen. Dropping
            // the mask on "parsing finished" is what left the user looking at an empty stage.
            // CharacterSceneView.onFirstFrame takes it down; the watchdog is there so a stage that
            // never renders cannot strand the user behind a permanent mask.
            stageWatchdog?.cancel()
            stageWatchdog = Task {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard !Task.isCancelled else { return }
                NSLog("[Stage] first frame never arrived")
                loading = false
                music.stop()
                stage.reportRenderFailure()
            }
        }
    }

    private func retryPreparation() {
        cancelPreparation()
        startPerform()
    }

    private func cancelPreparation() {
        preparationTask?.cancel()
        preparationTask = nil
        stageWatchdog?.cancel()
        stageWatchdog = nil
        loading = false
        performStartedAt = 0
        music.stop()
        vfx.remove()
        stage.unload()
        if step == .perform { step = .music }
    }

    private func stageDidRender() {
        guard loading, step == .perform, stage.isReady, stage.loadFailure == nil else { return }
        stageWatchdog?.cancel()
        stageWatchdog = nil
        // Only the first frame of a performance counts; this also fires when AR re-attaches.
        if performStartedAt > 0 {
            Track.log(.stageReady, ["character": character, "dance": dance,
                                    "ms": Track.ms(since: performStartedAt)])
            performStartedAt = 0
        }
        loading = false
    }

    /// Install/refresh stage VFX (attach to character screen scene, read music energy pulses).
    private func installVFX() {
        vfx.remove()
        // No chips on low-end, so nothing to install - and nothing should sneak in through a
        // restored selection either.
        guard DeviceTier.allowsStageVFX else {
            (arMode ? holder.scnView?.pointOfView?.camera : stage.controller.cameraNode?.camera)?
                .bloomIntensity = 0
            return
        }
        // AR renders through ARKit's own camera and its own scene, so both the bloom target and the
        // parent node differ from the screen stage. Pointing either at the controller was why the
        // effect chips changed state but nothing appeared in AR.
        let cam = arMode ? holder.scnView?.pointOfView?.camera : stage.controller.cameraNode?.camera
        guard vfxOn else { cam?.bloomIntensity = 0; return }
        // Bloom post-processing: Only let ultra-bright glowing particles produce a soft halo (high threshold to avoid overexposing character's white clothes)
        // Disable bloom on low-end devices (DeviceTier) to eliminate lag from fullscreen Gaussian blur.
        // The camera tone-maps now (wantsHDR), so a 0.92 threshold caught the character's own
        // white clothing and wrapped them in a glow. Only the VFX particles should bloom.
        cam?.bloomIntensity = DeviceTier.bloomIntensity * 0.55
        cam?.bloomThreshold = 1.15
        cam?.bloomBlurRadius = 14
        vfx.preset = vfxPreset
        // In AR the container already sits the character's feet on its own origin, so the effects
        // start at 0 there and ride the anchor's scale.
        let parent = arMode ? arContainer : stage.controller.scene.rootNode
        guard let parent else { return }        // AR, nothing placed yet - installed again on placement
        vfx.install(in: parent,
                    feetY: arMode ? 0 : stage.controller.feetY,
                    height: stage.controller.modelHeight,
                    level: { [weak music] in music?.currentLevel() ?? 0 })
    }

    private func select(music track: MusicTrack) {
        HapticManager.selection()
        selectedMusic = track
        music.play(track)   // Audition
        Track.log(.musicSelected, ["music": AnalyticsEventParameters.musicIdentifier(track.id)])
    }
}

/// AR coaching component: Displayed when the user has not placed the character.
struct ARCoachView: View {
    /// Shown on the first AR session and then never again.
    ///
    /// It explains a gesture - aim at the floor, tap - which is the kind of thing a person needs
    /// told once. Showing it on every entry means the panel is in the way of the shot for everyone
    /// who already knows, and it is the single largest thing on screen.
    private static let seenKey = "ar_coach_seen"
    static var hasBeenSeen: Bool {
        get { UserDefaults.standard.bool(forKey: seenKey) }
        set { UserDefaults.standard.set(newValue, forKey: seenKey) }
    }

    @State private var isAnimating = false

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.2), lineWidth: 2)
                    .frame(width: 80, height: 80)

                Image(systemName: "iphone.radiowaves.left.and.right")
                    .font(.system(size: 30))
                    .foregroundStyle(.white)
                    .offset(x: isAnimating ? 15 : -15)
                    .animation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true), value: isAnimating)
            }

            VStack(spacing: 8) {
                Text("Scan Your Space")
                    .font(.headline)
                Text("Slowly move your phone to find a flat floor")
                    .font(.subheadline)
                    .opacity(0.8)
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 40)

            Text("Tap on floor to place character")
                .font(.caption.bold())
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .foregroundStyle(.white)
                .padding(.top, 10)
        }
        .padding(.vertical, 40)
        .background(
            RadialGradient(colors: [.black.opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: 300)
        )
        // Nothing here is interactive, and this panel sits dead centre - exactly where the reticle
        // is and where the user aims to place the character. A SwiftUI background is hit-testable
        // across its whole rect even where it is fully transparent, so it was swallowing every
        // placement tap before it could reach the ARSCNView underneath: the character could never
        // be placed, and the panel it blocked only goes away once the character *is* placed.
        .allowsHitTesting(false)
        .onAppear { isAnimating = true }
    }
}

// MARK: - Exporting HUD

private struct ExportingHUD: View {
    let progress: Float

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()

            VStack(spacing: 16) {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.3)

                VStack(spacing: 8) {
                    Text(L("Mixing music & exporting…"))
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

