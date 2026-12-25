//
//  HomeView.swift
//  Animo3D
//
//  The Create tab features the same performance in the live cover and video generator.
//

import SwiftUI

enum HomeDest: Int, Identifiable {
    case studio, video, tripo
    var id: Int { rawValue }
}

/// A single studio launch configuration (pre-selectable character/dance).
struct StudioLaunch: Identifiable {
    let id = UUID()
    var character: String? = nil
    var dance: String? = nil
    var quickPerformance: ProContentAccess.FreePerformance? = nil
}

struct HomeView: View {
    @ObservedObject private var remoteAssets = RemoteAssets.shared
    @ObservedObject private var pro = ProStore.shared
    @State private var launch: StudioLaunch?
    @State private var movie: DanceMovieRequest?
    @State private var pendingLaunch: StudioLaunch?
    @State private var showPaywall = false

    @State private var showVideo = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var is3DViewRendered = false

    private var contentAccess: ProContentAccess { remoteAssets.proContentAccess }

    private var showsLivePreviews: Bool {
        is3DViewRendered && !reduceMotion && launch == nil && movie == nil && !showVideo && !showPaywall
    }

    private func openStudio(_ request: StudioLaunch) {
        if let id = request.character, pro.characterLocked(id, in: contentAccess) {
            Track.log(.lockedItemTapped, ["kind": "character", "id": id, "source": "home"])
            pendingLaunch = request
            showPaywall = true
            return
        }
        if let id = request.dance, pro.danceLocked(id, in: contentAccess) {
            Track.log(.lockedItemTapped, ["kind": "dance", "id": id, "source": "home"])
            pendingLaunch = request
            showPaywall = true
            return
        }
        if let id = request.character {
            Track.log(.characterSelected, ["character": id, "source": "home_grid"])
        }
        if let id = request.dance {
            Track.log(.danceSelected, ["dance": id, "source": "home_carousel"])
        }
        launch = request
    }

    private func resumePendingLaunch() {
        guard let request = pendingLaunch else { return }
        pendingLaunch = nil
        if let id = request.character, pro.characterLocked(id, in: contentAccess) { return }
        if let id = request.dance, pro.danceLocked(id, in: contentAccess) { return }
        openStudio(request)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let compact = geometry.size.height < 620 && geometry.size.width < 500
                let inset: CGFloat = geometry.size.width < 370 ? 12 : 18
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HomeHeader()
                            .padding(.bottom, compact ? 5 : 12)
                        creationActions(compact: compact)
                        charactersSection(compact: compact)
                            .padding(.top, compact ? 5 : 12)
                        dancesSection
                            .padding(.top, 24)
                    }
                    .padding(.horizontal, inset)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
                .clipped()
            }
            .background(LivoTheme.homePaper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .trackScreen("Home")
            .fullScreenCover(isPresented: $showPaywall, onDismiss: resumePendingLaunch) {
                PaywallView(onClose: { showPaywall = false }, source: "home_content")
            }
            .fullScreenCover(item: $movie) { request in
                DanceMovieView(request: request)
            }
            .fullScreenCover(item: $launch) { request in
                studioCover(
                    DanceStudioView(
                        initialCharacter: request.character,
                        initialDance: request.dance,
                        quickPerformance: request.quickPerformance
                    )
                )
            }
            .fullScreenCover(isPresented: $showVideo) {
                studioCover(VideoDriveView())
            }
            .overlay {
                if remoteAssets.state == .unavailable && remoteAssets.characters.isEmpty {
                    catalogWait
                }
            }
            .task {
                // Let the splash transition finish before starting the SceneKit preview.
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled else { return }
                is3DViewRendered = true
            }
            .onDisappear { is3DViewRendered = false }
        }
    }

    private func charactersSection(compact: Bool) -> some View {
        let column = GridItem(.flexible(), spacing: 10, alignment: .top)
        let columns = Array(repeating: column, count: typeSize.isAccessibilitySize ? 2 : 3)
        let featured = Array(remoteAssets.characters.prefix(3).enumerated())
        return VStack(alignment: .leading, spacing: compact ? 2 : 5) {
            sectionHeader("Featured Dancers") {
                AppRouter.shared.openCharacters(.mine)
            }
            LazyVGrid(columns: columns, spacing: 12) {
                if remoteAssets.characters.isEmpty {
                    ForEach(columns.indices, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 17)
                            .fill(.quaternary)
                            .aspectRatio(1, contentMode: .fit)
                            .accessibilityHidden(true)
                    }
                } else {
                    ForEach(featured, id: \.element.id) { index, character in
                        Button {
                            HapticManager.light()
                            openStudio(StudioLaunch(character: character.id))
                        } label: {
                            CharacterPortrait(
                                character: character,
                                featuredStyle: index,
                                compact: compact,
                                locked: pro.characterLocked(character.id, in: contentAccess)
                            )
                        }
                        .buttonStyle(CardButtonStyle())
                    }
                }
            }
        }
    }

    // Keep the catalog indices for thumbnail caching and include the bundled dance when available.
    private var trendingDances: [(offset: Int, element: DanceItem)] {
        let catalog = remoteAssets.dances.enumerated()
        var picks = Array(catalog.prefix(6))
        if let bundled = catalog.first(where: { BuiltInAssets.isBuiltIn(dance: $0.element.id) }),
           bundled.offset >= picks.count {
            picks[picks.count - 1] = bundled
        }

        // Show a mix of genres before repeating the same style.
        var genres = Set<String>()
        var firstPicks: [(offset: Int, element: DanceItem)] = []
        var others: [(offset: Int, element: DanceItem)] = []
        for entry in picks {
            if genres.insert(entry.element.categories?.first ?? "").inserted {
                firstPicks.append(entry)
            } else {
                others.append(entry)
            }
        }
        return firstPicks + others
    }

    private var dancesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("Trending Dances") {
                launch = StudioLaunch(character: contentAccess.freeCharacterIDs.first)
            }
            if remoteAssets.dances.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            }
            LazyVStack(spacing: 0) {
                ForEach(trendingDances, id: \.element.id) { index, dance in
                    let category = remoteAssets.danceCategories.first { $0.id == dance.categories?.first }
                    Button {
                        openStudio(StudioLaunch(dance: dance.id))
                    } label: {
                        HomeDanceRow(
                            dance: dance,
                            style: index,
                            category: category?.name,
                            locked: pro.danceLocked(dance.id, in: contentAccess),
                            allowsPreview: showsLivePreviews
                        )
                    }
                    .buttonStyle(CardButtonStyle())
                    .accessibilityIdentifier("home.dance.\(dance.id)")
                }
            }
        }
    }

    private func sectionHeader(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
                .font(.title3.bold())
                .tracking(-0.5)
            Spacer(minLength: 8)
            Button(action: action) {
                HStack(spacing: 4) {
                    Text("See all")
                    Image(systemName: "chevron.right").font(.caption.bold())
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(Text(title)), \(Text("See all"))"))
        }
    }

    private var catalogWait: some View {
        ZStack {
            BrandLoading.ground

            VStack(spacing: 14) {
                Image(systemName: remoteAssets.state == .unavailable
                      ? "wifi.exclamationmark" : "sparkles")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.bottom, 6)

                if remoteAssets.state == .unavailable {
                    Text("Can't reach the studio")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Check your connection. This keeps trying on its own.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.center)
                    Button {
                        HapticManager.light()
                        remoteAssets.retry()
                    } label: {
                        Text("Try Again")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 26).padding(.vertical, 11)
                            .background(Capsule().fill(.white))
                    }
                    .padding(.top, 8)
                } else {
                    Text("Loading your studio")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    BrandShimmerBar().padding(.top, 4)
                }
            }
            .padding(36)
        }
    }

    // MARK: - Creation shortcuts

    private func creationActions(compact: Bool) -> some View {
        let performance = contentAccess.freePerformance
        return HomeCreationActions(
            danceName: performance.flatMap { remoteAssets.dance($0.danceID)?.name },
            musicName: MusicTrack.performancePreset?.name,
            compact: compact,
            openVideo: {
                HapticManager.medium()
                showVideo = true
                Track.log(.videoDriveStarted)
            },
            generateVideo: {
                guard let performance else { return }
                HapticManager.medium()
                movie = DanceMovieRequest(
                    character: performance.characterID,
                    dance: performance.danceID,
                    music: MusicTrack.performancePreset,
                    stageID: CharacterSceneController.Stage.plaza.id,
                    format: .portrait
                )
            },
            startPerformance: {
                guard let performance else { return }
                HapticManager.medium()
                launch = StudioLaunch(quickPerformance: performance)
                Track.log(.studioStep, ["step": "start", "source": "home_quick_performance"])
            },
            openStudio: {
                HapticManager.medium()
                launch = StudioLaunch()
                Track.log(.studioStep, ["step": "start", "source": "home_studio"])
            }
        ) {
            if let performance, showsLivePreviews {
                LiveDanceView(
                    character: performance.characterID,
                    dance: performance.danceID,
                    accent: Color(rgb: 0x89DFFF)
                )
                .id(performance)
            } else {
                Image("ProDanceFreestyle")
                    .resizable()
                    .scaledToFit()
            }
        }
    }

    /// Fullscreen studio container (includes close button)
    private func studioCover<V: View>(_ content: V) -> some View {
        NavigationStack {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        launch = nil
                        showVideo = false
                    } label: {
                        Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(.primary)
                    }
                }
            }
        }
    }
}
