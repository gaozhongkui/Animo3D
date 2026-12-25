import SwiftUI

struct HomeHeader: View {
    var body: some View {
        HStack {
            LivoWordmark(animated: true)
            Spacer(minLength: 10)
            Button {
                AppRouter.shared.openCharacters(.community)
            } label: {
                Label("Community", systemImage: "globe")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.community")
        }
    }
}

struct HomeDanceRow: View {
    let dance: DanceItem
    let style: Int
    let category: String?
    let locked: Bool
    let allowsPreview: Bool

    @State private var visible = false

    private var subtitle: String {
        let duration = dance.duration.flatMap { seconds -> String? in
            guard seconds.isFinite, seconds > 0 else { return nil }
            return Duration.seconds(max(1, seconds.rounded()))
                .formatted(.units(allowed: [.seconds], width: .narrow))
        }
        return [category.map { L($0) }, duration]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            cover
                .frame(width: 88, height: 88)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: dance.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(LivoTheme.ink)
                if !subtitle.isEmpty {
                    Text(verbatim: subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if locked { ProLockBadge() }
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var cover: some View {
        let card = DanceCardView(
            character: BuiltInAssets.characterId,
            dance: dance.id,
            style: style,
            animated: allowsPreview && visible,
            featured: true
        )
        .accessibilityHidden(true)

        if #available(iOS 18, *) {
            card.onScrollVisibilityChange(threshold: 0.7) { visible = $0 }
        } else {
            card
        }
    }
}
