import SwiftUI

struct HomeCreationActions<Preview: View>: View {
    let danceName: String?
    let musicName: String?
    let compact: Bool
    let openVideo: () -> Void
    let generateVideo: () -> Void
    let startPerformance: () -> Void
    let openStudio: () -> Void
    @ViewBuilder let preview: () -> Preview

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: compact ? 10 : 14) {
            if let danceName {
                performanceCover(danceName)
            }

            let layout = typeSize >= .xxLarge
                ? AnyLayout(VStackLayout(spacing: 10))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                shortcut(
                    title: "Video Drive",
                    detail: "Use a clip",
                    symbol: "video.fill",
                    color: Color(rgb: 0x2567F6),
                    background: Color(rgb: 0xE0EBFF),
                    angle: -6,
                    action: openVideo
                )
                .accessibilityIdentifier("home.videoDrive")

                shortcut(
                    title: "Studio",
                    detail: "Mix your own",
                    symbol: "slider.horizontal.3",
                    color: Color(rgb: 0x107BDC),
                    background: Color(rgb: 0xDFF3FF),
                    angle: 6,
                    action: openStudio
                )
                .accessibilityIdentifier("home.studio")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(CardButtonStyle())
    }

    private func performanceCover(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Reserve space for the artwork independently of the localized button height.
            Color.clear
                .aspectRatio(compact ? 1.53 : 1.23, contentMode: .fit)
                .frame(maxHeight: compact ? 236 : 328)
                .frame(maxWidth: .infinity)
                .overlay {
                    GeometryReader { geometry in
                        let size = geometry.size
                        preview()
                            .frame(width: size.height * 0.81, height: size.height * 1.08)
                            .position(x: size.width * 0.72, y: size.height * 0.51)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        coverLabels(name, size: size)
                    }
                }

            Button(action: generateVideo) {
                Label("Generate Video", systemImage: "play.rectangle")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 34)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: compact ? 44 : 50)
                    .overlay(alignment: .trailing) {
                        Image(systemName: "arrow.up.right")
                            .font(.subheadline.weight(.semibold))
                            .padding(.trailing, 17)
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(LivoTheme.cobalt)
                    .background(.white, in: Capsule())
            }
            .accessibilityIdentifier("home.generateVideo")
            .padding(.horizontal, 18)
            .padding(.bottom, compact ? 14 : 18)
        }
        .foregroundStyle(Color(rgb: 0xF8FCFF))
        .background(SpotlightStage())
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func coverLabels(_ name: String, size: CGSize) -> some View {
        let inset = size.width * 0.056
        let fontSize = min(size.height * 0.215, size.width * 0.17)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Circle().fill(Color(rgb: 0x6DE5FF)).frame(width: 6, height: 6)
                Text("Featured dance")
                    .textCase(.uppercase)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(Color(rgb: 0xBDEBFF))
            }

            Spacer(minLength: 4)
            coverTitle(name, fontSize: fontSize)
                .font(.system(size: fontSize, weight: .black).italic())
                .tracking(-fontSize * 0.055)
                .lineLimit(2)
                .minimumScaleFactor(0.35)
                .rotationEffect(.degrees(-5))
                .shadow(color: Color(rgb: 0x1452CB), radius: 0, y: 3)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: name))
            Spacer(minLength: 4)

            if let musicName {
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .foregroundStyle(Color(rgb: 0x77E4FF))
                        .accessibilityHidden(true)
                    Text(verbatim: musicName)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(.system(size: 13, weight: .medium))
            }

            Button(action: startPerformance) {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11))
                        .frame(width: 29, height: 29)
                        .background(.white.opacity(0.08), in: Circle())
                        .overlay(Circle().stroke(.white.opacity(0.65)))
                    Text("Perform")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Start Performance")
            .accessibilityIdentifier("home.quickPerformance")
            .padding(.top, compact ? 2 : 9)
        }
        .frame(width: size.width * 0.42, alignment: .leading)
        .padding(.leading, inset)
        .padding(.top, size.height * 0.08)
        .padding(.bottom, size.height * 0.1)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    @ViewBuilder
    private func coverTitle(_ name: String, fontSize: CGFloat) -> some View {
        if name == "Hip Hop Dancing" {
            VStack(alignment: .leading, spacing: -fontSize * 0.32) {
                Text(verbatim: "HIP")
                Text(verbatim: "HOP")
            }
        } else {
            Text(verbatim: name.uppercased())
        }
    }

    private func shortcut(
        title: LocalizedStringKey,
        detail: LocalizedStringKey,
        symbol: String,
        color: Color,
        background: Color,
        angle: Double,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: compact ? 7 : 10) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 37, height: 37)
                    .background(color, in: RoundedRectangle(cornerRadius: 13))
                    .rotationEffect(.degrees(angle))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.callout.bold())
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color(rgb: 0x3B5379))
                }
                .multilineTextAlignment(.leading)
                .lineLimit(typeSize >= .xxLarge ? nil : 2)
                .minimumScaleFactor(0.78)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, compact ? 9 : 12)
            .padding(.vertical, 10)
            .frame(
                maxWidth: .infinity,
                minHeight: compact ? 62 : 71,
                maxHeight: .infinity,
                alignment: .leading
            )
            .foregroundStyle(Color(rgb: 0x101E3C))
            .background(background, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        }
    }
}
