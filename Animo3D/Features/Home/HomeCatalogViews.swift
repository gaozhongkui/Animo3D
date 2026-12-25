import SwiftUI

struct HomeHeader: View {
    var body: some View {
        HStack {
            LivoWordmark()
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
    let categories: [DanceCategory]
    let locked: Bool

    private var subtitle: String {
        let category = categories.first { $0.id == dance.categories?.first }
        let duration = dance.duration.map { seconds in
            Duration.seconds(seconds).formatted(.units(allowed: [.seconds], width: .narrow))
        }
        return [category.map { L($0.name) }, duration]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 13) {
            DanceCardView(
                character: BuiltInAssets.characterId,
                dance: dance.id,
                style: style,
                featured: true
            )
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: dance.name)
                    .font(.callout.weight(.semibold))
                if !subtitle.isEmpty {
                    Text(verbatim: subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if locked { ProLockBadge() }
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}
