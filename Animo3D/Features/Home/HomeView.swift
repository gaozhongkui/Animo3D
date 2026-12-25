//
//  HomeView.swift
//  Animo3D
//
//  "Create" Tab: Content launchpad.
//  Video Drive, a ready-to-play performance and the custom studio share the first screen.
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

/// The showcase character for the trend cards: the built-in one, so the live card needs no
/// download. Read through a function rather than stored, because the built-in id now comes from the
/// index rather than a compile-time constant.
private var showcaseCharacter: String { BuiltInAssets.characterId }

struct HomeView: View {
    @ObservedObject private var remoteAssets = RemoteAssets.shared
    @ObservedObject private var pro = ProStore.shared
    @State private var launch: StudioLaunch?
    @State private var movie: DanceMovieRequest?
    @State private var pendingLaunch: StudioLaunch?
    @State private var showPaywall = false

    private var contentAccess: ProContentAccess { remoteAssets.proContentAccess }
    @State private var showVideo = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var is3DViewRendered = false

    private var showsLivePreviews: Bool {
        is3DViewRendered && !reduceMotion && launch == nil && movie == nil && !showVideo && !showPaywall
    }

    /// One gutter for the whole page, matching the inset of the large navigation title.
    ///
    /// The sections used to mix `.padding(.horizontal)` (16) with a hand-written 20, so the left
    /// edge of the screen stepped in and out as you scrolled past each heading - and the headings
    /// that did use 20 sat visibly proud of "Create" above them.
    private let gutter: CGFloat = 16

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

    // The carousels and banners are their own properties, not inlined in `body`: the whole screen in
    // one result builder is more than the Swift 6.2 type checker can solve (it crashes outright once
    // a non-literal is referenced inside them).
    private var charactersSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Featured Dancers") {
                AppRouter.shared.openCharacters(.mine)
            }

            // Adaptive grid: 2 columns on iPhone, up to 4-5 on iPad Pro
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 16)], spacing: 20) {
                if remoteAssets.characters.isEmpty {
                    // 数据未就绪时展现高级骨架流光屏
                    ForEach(0..<4, id: \.self) { i in
                        skeletonCard(aspectRatio: 3.0 / 4.0)
                    }
                } else {
                    ForEach(Array(remoteAssets.characters.prefix(4).enumerated()), id: \.element.id) { i, c in
                        Button {
                            HapticManager.light()
                            openStudio(StudioLaunch(character: c.id))
                        } label: {
                            CharacterCard(
                                name: c.name,
                                characterKey: c.id,
                                style: i,
                                isLocked: pro.characterLocked(c.id, in: contentAccess)
                            )
                        }
                        .buttonStyle(CardButtonStyle())
                    }
                }
            }
            .padding(.horizontal, gutter)
        }
    }

    private var dancesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Trending Dances") {
                launch = StudioLaunch()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    if remoteAssets.dances.isEmpty {
                        // 推荐栏骨架屏横滑插值
                        ForEach(0..<5, id: \.self) { _ in
                            skeletonCard(width: 140, height: 186)
                        }
                    } else {
                        ForEach(Array(remoteAssets.dances.prefix(8).enumerated()), id: \.element.id) { i, d in
                            Button {
                                openStudio(StudioLaunch(dance: d.id))
                            } label: {
                                posterCard(title: d.name, isLocked: pro.danceLocked(d.id, in: contentAccess)) {
                                    if i == 0 && showsLivePreviews {
                                        CardBackdrop(style: 0)
                                            .overlay(LiveDanceView(character: showcaseCharacter, dance: d.id,
                                                                   accent: CardBackdrop.accent(for: 0)))
                                    } else {
                                        DanceCardView(character: showcaseCharacter, dance: d.id, style: i)
                                    }
                                }
                            }.buttonStyle(CardButtonStyle())
                        }
                    }
                }
                .padding(.horizontal, gutter)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    creationActions
                    charactersSection
                    dancesSection

                    Button {
                        AppRouter.shared.openCharacters(.community)
                    } label: {
                        actionCard(
                            icon: "globe.americas.fill",
                            title: "Browse the Community",
                            subtitle: "Thousands of shared 3D models, ready to view in AR",
                            iconFill: communityGradient
                        )
                    }
                    .buttonStyle(CardButtonStyle())
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, gutter)
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
                .frame(maxWidth: 760, alignment: .leading) // iPad constraint
                .frame(maxWidth: .infinity) // Centre in page
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Create")
            .navigationBarTitleDisplayMode(.large)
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
            // 骨架屏秒开优化：正常网络流加载时绝不采用大黑块弹窗强行中断创作者体验，唯有在网络死锁完全不可用(.unavailable)时才启动阻断异常提示层
            .overlay { if remoteAssets.state == .unavailable && remoteAssets.characters.isEmpty { catalogWait } }
            .onAppear {
                // 延迟一小段安全转场时间（0.35秒），确保闪屏页面淡出与路由切换动画完全平滑渲染完毕后，再激活 3D 引擎。
                // 这样能将闪屏到主页的 CPU 瞬间吞吐卡顿彻底降为 0，带来丝滑顺畅的德芙般转场。
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    withAnimation(.easeIn(duration: 0.35)) {
                        is3DViewRendered = true
                    }
                }
            }
        }
    }

    /// Shown when the home screen has nothing to draw: the catalog is late, or unreachable.
    ///
    /// The splash covers the normal wait, so by the time anyone sees this something is wrong and the
    /// screen's job is to say so and offer a way out. It used to be a system `ProgressView` on flat
    /// `systemGroupedBackground` - a grey screen with a spinner, in an app that is otherwise a dark
    /// neon stage, and shown *after* the splash had already made the user wait.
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

    private var creationActions: some View {
        let performance = contentAccess.freePerformance
        return HomeCreationActions(
            performanceTitle: performance.flatMap(performanceTitle),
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
            bannerPreview(performance)
        }
        .padding(.horizontal, gutter)
    }

    private func performanceTitle(_ performance: ProContentAccess.FreePerformance) -> String? {
        guard let dance = remoteAssets.dances.first(where: { $0.id == performance.danceID }) else {
            return nil
        }
        guard let music = MusicTrack.performancePreset else { return dance.name }
        return "\(dance.name) · ♫ \(music.name)"
    }

    private func bannerPreview(_ performance: ProContentAccess.FreePerformance?) -> some View {
        let width: CGFloat = sizeClass == .regular ? 168 : 112
        return ZStack {
            if let performance, showsLivePreviews {
                LiveDanceView(
                    character: performance.characterID,
                    dance: performance.danceID,
                    accent: CardBackdrop.accent(for: 1)
                )
                .id(performance)
            } else {
                Image(systemName: "figure.dance")
                    .font(.system(size: 66, weight: .light))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(width: width, height: width * 4 / 3)
    }

    /// A dance tile. 3:4 like the character cards, so the two carousels share a rhythm.
    ///
    /// It carried a subtitle that read "Hot Trend" on every single card - a second line of type
    /// that told the user nothing. The section heading already says what these are.
    private func posterCard<Thumb: View>(
        title: String,
        isLocked: Bool,
        @ViewBuilder thumb: () -> Thumb
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                thumb()
                    .frame(width: 140, height: 186)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                if !isLocked {
                    Image(systemName: "sparkles")
                        .font(.caption2)
                        .padding(6)
                        .background(.ultraThinMaterial, in: Circle())
                        .padding(8)
                }
            }
            .overlay(alignment: .topLeading) {
                if isLocked { ProLockBadge().padding(8) }
            }
            .shadow(color: .black.opacity(0.06), radius: 8, y: 4)

            // Fixed width, one line: a long dance name used to stretch its own tile wider than the
            // rest and knock the row out of step.
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .frame(width: 132, alignment: .leading)
                .padding(.horizontal, 4)
        }
    }

    /// The brand indigo/violet, the same pair the paywall and the app icon use.
    private var communityGradient: LinearGradient {
        LinearGradient(colors: [Color(rgb: 0x6366F1), Color(rgb: 0xA855F7)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// `iconFill` is any `ShapeStyle`, not a `Color`, so a row can carry a gradient tile.
    private func actionCard<Fill: ShapeStyle>(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey, iconFill: Fill) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(iconFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.03), radius: 5, x: 0, y: 2)
    }

    private func sectionHeader(_ t: LocalizedStringKey, action: (() -> Void)? = nil) -> some View {
        HStack {
            Text(t)
                .font(.system(size: 20, weight: .bold, design: .rounded))
            Spacer()
            if let action = action {
                Button(action: action) {
                    Text("All")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
            }
        }
        .padding(.horizontal, gutter)
    }

    /// 高级毛玻璃流光数字骨架屏组件 (Glassmorphism Shimmer Skeleton)
    @ViewBuilder
    private func skeletonCard(width: CGFloat? = nil, height: CGFloat? = nil, aspectRatio: CGFloat? = nil) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if let ratio = aspectRatio {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(.secondarySystemBackground))
                        .aspectRatio(ratio, contentMode: .fill)
                } else {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(.secondarySystemBackground))
                        .frame(width: width, height: height)
                }
            }
            .overlay {
                LinearGradient(colors: [Color.white.opacity(0), Color.white.opacity(0.08), Color.white.opacity(0)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .rotationEffect(.degrees(30))
            }
            .overlay {
                // 呼吸灯光感反馈，平滑削减冷启动尴尬
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.04), lineWidth: 0.5)
            }

            // 骨架屏伪文字线
            Capsule()
                .fill(Color(.label).opacity(0.04))
                .frame(width: width != nil ? width! * 0.7 : 90, height: 14)
                .padding(.leading, 4)
        }
    }

    /// Fullscreen studio container (includes close button)
    private func studioCover<V: View>(_ content: V) -> some View {
        NavigationStack {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { launch = nil; showVideo = false } label: {
                        Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(.primary)
                    }
                }
            }
        }
    }
}
