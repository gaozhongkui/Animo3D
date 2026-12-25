import SwiftUI

/// Dance covers use the same sun and horizon as the featured performance.
struct CardBackdrop: View {
    let style: Int

    private static let lights = [
        Color(rgb: 0x7CD6FF),
        Color(rgb: 0x99AEFF),
        Color(rgb: 0x5FE1EB),
        Color(rgb: 0x68A9FF),
        Color(rgb: 0xB1C9FF)
    ]

    static func accent(for style: Int) -> Color {
        let index = style % lights.count
        return lights[index < 0 ? index + lights.count : index]
    }

    static func accentUIColor(for style: Int) -> UIColor {
        UIColor(accent(for: style))
    }

    var body: some View {
        let light = Self.accent(for: style)
        GeometryReader { geometry in
            let size = geometry.size
            let diameter = min(size.width * 0.86, size.height * 0.72)
            LivoTheme.stage
            Circle()
                .fill(
                    LinearGradient(
                        colors: [light, light.opacity(0.28)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: diameter, height: diameter)
                .position(x: size.width / 2, y: size.height * 0.4)
            Ellipse()
                .stroke(light.opacity(0.48), lineWidth: 1)
                .frame(width: size.width * 0.88, height: diameter * 0.18)
                .position(x: size.width / 2, y: size.height * 0.74)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}
