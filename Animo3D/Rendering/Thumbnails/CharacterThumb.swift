import SwiftUI

struct CharacterPortrait: View {
    let character: CharacterItem
    var featuredStyle: Int? = nil
    var compact = false
    let locked: Bool
    var selected = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var portraitImage: UIImage?
    @State private var image: UIImage?
    @State private var unavailable = false

    private var backdrop: LinearGradient {
        guard let style = featuredStyle else { return LivoTheme.silver }
        let palette: [Color]
        switch style % 4 {
        case 0: palette = [Color(rgb: 0xE2ECFF), Color(rgb: 0x96B2FE)]
        case 1: palette = [Color(rgb: 0xCAF1FF), Color(rgb: 0x66BDD9)]
        case 2: palette = [Color(rgb: 0xE2E2FF), Color(rgb: 0x9DABF2)]
        default: palette = [Color(rgb: 0xD0E9FF), Color(rgb: 0x87BDF4)]
        }
        return LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        VStack(alignment: compact ? .center : .leading, spacing: compact ? 4 : 7) {
            backdrop
                .aspectRatio(compact ? 1 : 1.04, contentMode: .fit)
                .frame(maxWidth: compact ? 54 : .infinity)
                .overlay {
                    portrait
                        .scaleEffect(selected && !reduceMotion ? 1.035 : 1, anchor: .center)
                }
                .clipShape(RoundedRectangle(cornerRadius: compact ? 27 : 17, style: .continuous))
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .strokeBorder(LivoTheme.cobalt, lineWidth: 3)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white, LivoTheme.cobalt)
                            .padding(9)
                            .transition(.scale.combined(with: .opacity))
                            .accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: compact ? 9 : 11))
                            .frame(width: compact ? 18 : 24, height: compact ? 18 : 24)
                            .foregroundStyle(featuredStyle == nil ? LivoTheme.charcoal : .white)
                            .background(
                                featuredStyle == nil ? .white.opacity(0.9) : .black.opacity(0.56),
                                in: Circle()
                            )
                            .padding(compact ? 0 : 6)
                            .accessibilityLabel("Requires Pro")
                    }
                }
            Text(verbatim: character.name)
                .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(compact ? .center : .leading)
        }
        .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.78), value: selected)
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .task(id: character.id) {
            image = nil
            unavailable = false
            let portrait = await ThumbRenderer.shared.portrait(character.id)
            guard !Task.isCancelled else { return }
            portraitImage = portrait
            guard portrait == nil else { return }
            let thumbnail = await ThumbRenderer.shared.characterImage(character.id)
            guard !Task.isCancelled else { return }
            image = thumbnail
            unavailable = thumbnail == nil
        }
    }

    @ViewBuilder private var portrait: some View {
        if let portraitImage {
            Image(uiImage: portraitImage)
                .resizable()
                .scaledToFill()
                .accessibilityHidden(true)
        } else if let image {
            GeometryReader { geometry in
                // Catalog portraits are centered full-body poses with padding above the head.
                let width = geometry.size.width
                let photoWidth = width * (character.thumb == nil ? 1.25 : 3.2)
                let photoHeight = photoWidth * image.size.height / image.size.width
                Image(uiImage: image)
                    .resizable()
                    .frame(width: photoWidth, height: photoHeight)
                    .position(x: width / 2, y: character.thumb == nil ? width * 0.75 : photoHeight * 0.33)
            }
            .accessibilityHidden(true)
        } else if unavailable {
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.title2)
        } else {
            ProgressView()
        }
    }
}

struct CharacterSelectionGrid: View {
    let characters: [CharacterItem]
    let selection: String
    let locked: (String) -> Bool
    let select: (String) -> Void
    var preview: ((CharacterItem) -> Void)?

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 144), spacing: 14)], spacing: 18) {
                ForEach(characters) { character in
                    Button {
                        HapticManager.light()
                        select(character.id)
                    } label: {
                        CharacterPortrait(
                            character: character,
                            locked: locked(character.id),
                            selected: selection == character.id
                        )
                    }
                    .buttonStyle(CardButtonStyle())
                    .overlay(alignment: .bottomTrailing) {
                        if let preview {
                            ZoomButton { preview(character) }
                                .padding(.trailing, 8)
                                .padding(.bottom, 34)
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
        }
        .clipped()
    }
}
