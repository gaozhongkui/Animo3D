//
//  SharedUI.swift
//  Animo3D
//
//  Shared colors, wordmark, controls and loading artwork.
//

import SwiftUI

/// The canvas and controls adapt to appearance. Artwork keeps its printed colors.
enum LivoTheme {
    static let paperColor = UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(white: 0.065, alpha: 1)
        }
        return UIColor(red: 0.973, green: 0.973, blue: 0.977, alpha: 1)
    }
    static let homePaper = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 0.04, green: 0.062, blue: 0.12, alpha: 1)
        }
        return UIColor(red: 0.965, green: 0.977, blue: 1, alpha: 1)
    })
    static let charcoal = Color(red: 0.125, green: 0.133, blue: 0.169)
    static let ink = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark { return .white }
        return UIColor(red: 0.098, green: 0.106, blue: 0.129, alpha: 1)
    })
    static let silver = LinearGradient(
        colors: [
            Color(uiColor: .systemGray6),
            Color(uiColor: .systemGray5),
            Color(uiColor: .systemGray4).opacity(0.86)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let paper = Color(uiColor: paperColor)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let navy = Color(red: 0.035, green: 0.082, blue: 0.20)
    static let ice = Color(red: 0.87, green: 0.947, blue: 1)
    static let blue = Color(red: 0.14, green: 0.42, blue: 1)
    static let cobalt = Color(red: 0.137, green: 0.357, blue: 0.894)
    static let accent = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 0.46, green: 0.67, blue: 1, alpha: 1)
        }
        return UIColor(LivoTheme.cobalt)
    })
    static let stage = LinearGradient(
        colors: [navy, Color(red: 0.063, green: 0.2, blue: 0.49)],
        startPoint: .bottomLeading,
        endPoint: .topTrailing
    )
}

struct LivoMark: View {
    var animated = false
    var color = LivoTheme.blue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Rectangle()
                    .frame(width: 6, height: index == 1 ? 26 : 20)
                    .scaleEffect(y: animated && !reduceMotion && !settled ? 0.3 : 1)
                    .animation(
                        .spring(response: 0.42, dampingFraction: 0.64)
                            .delay(Double(index) * 0.065),
                        value: settled
                    )
            }
        }
        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.45, d: 1, tx: 11, ty: 0))
        .padding(.trailing, 11)
        .foregroundStyle(color)
        .onAppear { settled = true }
        .accessibilityHidden(true)
    }
}

struct LivoWordmark: View {
    var animated = false
    var markColor = LivoTheme.blue

    var body: some View {
        HStack(alignment: .top, spacing: 3) {
            LivoMark(animated: animated, color: markColor).padding(.top, 5)
            Text(verbatim: "Livo")
                .font(.system(size: 31, weight: .black).italic())
                .tracking(-1.6)
            Text(verbatim: "3D")
                .font(.system(size: 16, weight: .black).italic())
                .padding(.top, 3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Livo 3D"))
    }
}

struct LivoPrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(enabled ? Color.white : Color.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(enabled ? LivoTheme.cobalt : Color(uiColor: .tertiarySystemFill), in: Capsule())
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct CircleButton: View {
    let system: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.body.weight(.semibold))
                .foregroundStyle(LivoTheme.ink)
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.primary.opacity(0.08)))
        }
    }
}

/// The app's loading vocabulary, shared by the splash and the stage HUD so the two do not drift.
///
/// Both used to invent their own: the splash a scaling logo on the system background, the stage a
/// rotating trimmed circle on full-screen `.ultraThinMaterial`. Neither looked like the other, and
/// the frosted one washed the stage out to grey behind it.
enum BrandLoading {
    static let light = LivoTheme.ice
    static let glow = LivoTheme.blue

    /// The ground everything loading sits on: the stage's own palette, never a system colour.
    static var ground: some View {
        ZStack {
            LivoTheme.charcoal
            Circle().fill(.white.opacity(0.055))
                .frame(width: 320, height: 320).blur(radius: 90)
                .offset(x: -90, y: -170)
            Circle().fill(.black.opacity(0.2))
                .frame(width: 300, height: 300).blur(radius: 90)
                .offset(x: 110, y: 150)
        }
        .ignoresSafeArea()
    }
}

/// A thin bar with a highlight travelling along it, for waits of unknown length.
///
/// Preferred over a spinner on a branded screen: a system `ProgressView` on top of the brand reads
/// as the brand having stalled, where a moving highlight reads as the brand still working.
struct BrandShimmerBar: View {
    var width: CGFloat = 160
    @State private var shift = false

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.white.opacity(0.12))
            Capsule()
                .fill(LinearGradient(colors: [.clear, BrandLoading.light, .clear],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: width * 0.44)
                .offset(x: shift ? width * 0.56 : -width * 0.56)
                .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: shift)
        }
        .frame(width: width, height: 3)
        .clipShape(Capsule())
        .onAppear { shift = true }
    }
}
