import SceneKit
import SwiftUI

/// Uses the bundled performance. No camera, photos or pose inference are needed for the example.
struct MotionGuide: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(LivoTheme.accent.opacity(0.065))
                .padding(12)
            Viewfinder()
                .stroke(
                    LivoTheme.accent.opacity(0.55),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                )
            DancePreview(
                character: BuiltInAssets.characterId,
                dance: BuiltInAssets.danceId,
                accent: LivoTheme.blue,
                showsSkeleton: true
            )
            .id(BuiltInAssets.characterId + "|" + BuiltInAssets.danceId)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .accessibilityHidden(true)
    }

    private struct Viewfinder: Shape {
        func path(in rect: CGRect) -> Path {
            let edge = min(24, rect.width / 8)
            var path = Path()
            for x in [rect.minX, rect.maxX] {
                for y in [rect.minY, rect.maxY] {
                    let corner = CGPoint(x: x, y: y)
                    let dx = x == rect.minX ? edge : -edge
                    let dy = y == rect.minY ? edge : -edge
                    path.move(to: CGPoint(x: x + dx, y: y))
                    path.addLine(to: CGPoint(x: x + dx / 2, y: y))
                    path.addQuadCurve(to: CGPoint(x: x, y: y + dy / 2), control: corner)
                    path.addLine(to: CGPoint(x: x, y: y + dy))
                }
            }
            return path
        }
    }
}

/// Draw the actual rig's projected joints after the player's camera update, on the same clock.
@MainActor
final class MotionGuideOverlay {
    private weak var view: SCNView?
    private let nodes: [SCNNode?]
    private let lines = CAShapeLayer()
    private let joints = CAShapeLayer()
    private let edges = [
        (0, 1), (1, 2), (3, 4), (4, 5), (0, 3), (0, 6), (3, 9),
        (6, 9), (6, 7), (7, 8), (9, 10), (10, 11)
    ]

    init(view: SCNView, controller: CharacterSceneController) {
        self.view = view
        nodes = [
            "leftUpperArm", "leftLowerArm", "leftHand",
            "rightUpperArm", "rightLowerArm", "rightHand",
            "leftUpperLeg", "leftLowerLeg", "leftFoot",
            "rightUpperLeg", "rightLowerLeg", "rightFoot"
        ].map { controller.humanoidNode($0) }

        lines.lineWidth = 2
        lines.strokeColor = UIColor.white.withAlphaComponent(0.9).cgColor
        lines.fillColor = nil
        joints.fillColor = UIColor(LivoTheme.cobalt).cgColor
        joints.strokeColor = UIColor.white.cgColor
        joints.lineWidth = 1.6
        view.layer.addSublayer(lines)
        view.layer.addSublayer(joints)
        view.clipsToBounds = true
    }

    func update() {
        guard let view, !view.bounds.isEmpty else { return }
        let points = nodes.map { node -> CGPoint? in
            guard let node else { return nil }
            let projected = view.projectPoint(node.worldPosition)
            guard projected.z > 0, projected.z < 1, projected.x.isFinite, projected.y.isFinite else {
                return nil
            }
            return CGPoint(x: CGFloat(projected.x), y: CGFloat(projected.y))
        }
        let connections = CGMutablePath()
        for (start, end) in edges {
            guard let from = points[start], let to = points[end] else { continue }
            connections.move(to: from)
            connections.addLine(to: to)
        }
        let markers = CGMutablePath()
        for case let point? in points {
            markers.addEllipse(in: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lines.frame = view.bounds
        lines.path = connections
        joints.frame = view.bounds
        joints.path = markers
        CATransaction.commit()
    }
}
