import SwiftUI

struct HomeCreationActions<Preview: View>: View {
    let performanceTitle: String?
    let openVideo: () -> Void
    let generateVideo: () -> Void
    let startPerformance: () -> Void
    let openStudio: () -> Void
    @ViewBuilder let preview: () -> Preview

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 14) {
            Button(action: openVideo) {
                videoBanner
            }
            .accessibilityIdentifier("home.videoDrive")

            VStack(spacing: 0) {
                if let performanceTitle {
                    Button(action: generateVideo) {
                        actionRow(
                            icon: "film.stack.fill",
                            tint: .purple,
                            title: "Generate Video",
                            detail: Text(verbatim: "9:16 · \(performanceTitle)")
                        )
                    }
                    .accessibilityIdentifier("home.generateVideo")

                    Divider().padding(.leading, 68)

                    Button(action: startPerformance) {
                        actionRow(
                            icon: "play.fill",
                            tint: .indigo,
                            title: "Start Performance",
                            detail: Text(verbatim: performanceTitle)
                        )
                    }
                    .accessibilityIdentifier("home.quickPerformance")

                    Divider().padding(.leading, 68)
                }

                Button(action: openStudio) {
                    actionRow(
                        icon: "slider.horizontal.3",
                        tint: .teal,
                        title: "Studio",
                        detail: Text("Characters & Dances")
                    )
                }
                .accessibilityIdentifier("home.studio")
            }
            .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(CardButtonStyle())
        .multilineTextAlignment(.leading)
    }

    private var videoBanner: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Video Drive")
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                Text("Animate from a video, processed on your device")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.93))
                ViewThatFits(in: .horizontal) {
                    Label("Start Now", systemImage: "video.fill")
                        .fixedSize()
                    Text("Start Now")
                        .multilineTextAlignment(.center)
                }
                .font(.subheadline.bold())
                .foregroundStyle(Color(rgb: 0x46289D))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 20)

            if typeSize < .xxLarge {
                preview()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .foregroundStyle(.white)
        .background {
            LinearGradient(
                colors: [Color(rgb: 0x322070), Color(rgb: 0x6143C9), Color(rgb: 0x933ED0)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .overlay {
                RadialGradient(
                    colors: [Color(rgb: 0xFF8DC5).opacity(0.68), .clear],
                    center: UnitPoint(x: 0.81, y: 0.4),
                    startRadius: 4,
                    endRadius: 136
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func actionRow(
        icon: String,
        tint: Color,
        title: LocalizedStringKey,
        detail: Text
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                detail
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.bold())
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}
