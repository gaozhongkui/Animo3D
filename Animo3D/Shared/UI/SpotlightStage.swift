import SwiftUI

struct SpotlightStage: View {
    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let diameter = size.height * 0.67
            let center = CGPoint(x: size.width * 0.75, y: size.height * 0.415)

            RadialGradient(
                colors: [0x167AFF, 0x1444AC, 0x102962, 0x071530].map { Color(rgb: $0) },
                center: UnitPoint(x: 0.88, y: 0.46),
                startRadius: 0,
                endRadius: size.width * 0.83
            )

            Circle()
                .fill(
                    LinearGradient(
                        colors: [0xCCFFFF, 0x65D5FF, 0x2785FF, 0x1742C9].map { Color(rgb: $0) },
                        startPoint: UnitPoint(x: 0.35, y: 0),
                        endPoint: UnitPoint(x: 0.65, y: 1)
                    )
                )
                .overlay {
                    Path { path in
                        for row in 0..<14 {
                            let y = diameter * (0.52 + CGFloat(row) * 0.036)
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: diameter, y: y))
                        }
                    }
                    .stroke(Color(rgb: 0x0F308F).opacity(0.18), lineWidth: 2)
                    .clipShape(Circle())
                }
                .frame(width: diameter, height: diameter)
                .shadow(color: Color(rgb: 0x18B6FF).opacity(0.35), radius: 24)
                .position(center)

            ForEach([0.30, 0.34], id: \.self) { ratio in
                Ellipse()
                    .stroke(Color(rgb: 0xBDE7FF).opacity(0.47), lineWidth: 0.8)
                    .frame(width: diameter * 1.25, height: diameter * ratio)
                    .rotationEffect(.degrees(-21))
                    .position(x: size.width * 0.8, y: size.height * 0.47)
            }

            Image(systemName: "sparkle")
                .font(.system(size: 20))
                .foregroundStyle(Color(rgb: 0xDCFAFF))
                .position(x: size.width * 0.49, y: size.height * 0.105)
        }
        .accessibilityHidden(true)
    }
}
