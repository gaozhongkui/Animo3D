import SwiftUI

/// Home thumbnails sit directly on the page, with a soft shadow under the dancer.
struct CardBackdrop: View {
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
        GeometryReader { geometry in
            let size = geometry.size
            Ellipse()
                .fill(.black.opacity(0.17))
                .frame(width: size.width * 0.54, height: size.height * 0.05)
                .blur(radius: size.height * 0.036)
                .position(x: size.width / 2, y: size.height * 0.9)
        }
        .accessibilityHidden(true)
    }
}
