import SwiftUI

/// Both creation flows count the performance itself as the last step.
struct CreationHeader: View {
    let title: LocalizedStringKey
    let caption: String
    let index: Int
    let count: Int
    let back: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            CircleButton(system: index == 0 ? "xmark" : "chevron.left", action: back)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: caption)
                    .font(.caption.bold())
                    .foregroundStyle(LivoTheme.accent)
                Text(title)
                    .font(.title2.bold())
                    .tracking(-0.6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                ForEach(0..<count, id: \.self) { step in
                    Capsule()
                        .fill(step <= index ? LivoTheme.accent : Color.secondary.opacity(0.2))
                        .frame(width: step == index ? 20 : 6, height: 6)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
    }
}
