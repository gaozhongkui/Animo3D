import Foundation
import CoreGraphics

nonisolated enum DanceMovieFormat: String, CaseIterable {
    case portrait = "9:16"
    case square = "1:1"
    case landscape = "16:9"
    case original = "Original"

    func size(viewport: CGSize, longSide: Int) -> CGSize {
        // A multiple of 32 keeps both sides of 16:9 even for H.264.
        let pixels = max(32, longSide / 32 * 32)
        let short = pixels / 16 * 9
        switch self {
        case .portrait:
            return CGSize(width: short, height: pixels)
        case .landscape:
            return CGSize(width: pixels, height: short)
        case .square:
            // Keep the same pixel budget as the rectangular presets.
            let side = pixels / 4 * 3
            return CGSize(width: side, height: side)
        case .original:
            guard viewport.width > 0, viewport.height > 0 else {
                return CGSize(width: short, height: pixels)
            }
            let scale = CGFloat(pixels) / max(viewport.width, viewport.height)
            func even(_ length: CGFloat) -> Int {
                max(2, Int((length * scale / 2).rounded()) * 2)
            }
            return CGSize(width: even(viewport.width), height: even(viewport.height))
        }
    }
}

/// A single pass through the take. The live player's loop transition is excluded.
nonisolated struct DanceMoviePlan {
    let size: CGSize
    let clipDuration: Float
    let fps: Int
    let frameCount: Int

    init?(size: CGSize, clipDuration: Float, speed: Float, fps: Int) {
        guard clipDuration.isFinite, clipDuration > 0, speed.isFinite, speed > 0,
              fps > 0, size.width >= 2, size.height >= 2 else { return nil }
        let count = (Double(clipDuration) / Double(speed) * Double(fps)).rounded(.up)
        guard let frames = Int(exactly: count) else { return nil }
        self.size = size
        self.clipDuration = clipDuration
        self.fps = fps
        frameCount = max(2, frames)
    }

    func sampleTime(frame: Int) -> Float {
        clipDuration * (Float(frame) / Float(frameCount - 1))
    }
}
