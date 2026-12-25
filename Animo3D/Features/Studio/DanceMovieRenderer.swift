import SceneKit
import SwiftUI

struct DanceMovieRequest: Identifiable {
    let id = UUID()
    let character: String
    let dance: String
    let music: MusicTrack?
    let stageID: String
    let format: DanceMovieFormat

    @MainActor
    var isAvailable: Bool {
        let access = RemoteAssets.shared.proContentAccess
        let isPro = ProStore.shared.isPro
        return access.canUseCharacter(character, isPro: isPro)
            && access.canUseDance(dance, isPro: isPro)
    }
}

@MainActor
enum DanceMovieRenderer {
    static func render(
        request: DanceMovieRequest,
        size: CGSize,
        progress: (Float) -> Void
    ) async throws -> URL {
        guard request.isAvailable else { throw AssetLoadingFailure(resource: .dance, reason: .unavailable) }
        let performer = DancePerformer(owner: "DanceMovie", groundEnabled: true)
        defer { performer.unload() }
        let controller = performer.controller
        controller.viewportAspect = Float(size.width / size.height)
        if ProStore.shared.isPro {
            controller.stage = await StageLibrary.shared.spec(for: request.stageID)
        }
        try Task.checkCancellation()
        guard await performer.load(character: request.character, dance: request.dance) else {
            try Task.checkCancellation()
            throw performer.loadFailure ?? AssetLoadingFailure(resource: .dance, reason: .invalid)
        }
        guard let camera = controller.cameraNode, let player = performer.takeForExport(),
              let plan = DanceMoviePlan(
                size: size,
                clipDuration: player.duration,
                speed: VRMAnimationPlayer.playbackSpeed,
                fps: DeviceTier.captureFPS
              ) else { throw RecordingError.sceneUnavailable }

        let framing = try await MovieFraming(controller: controller, player: player, plan: plan)
        let pro = ProStore.shared.isPro
        guard request.isAvailable else { throw AssetLoadingFailure(resource: .dance, reason: .unavailable) }
        if !pro { controller.stage = CharacterSceneController.Stage.plaza }
        let recorder = SceneViewRecorder()
        return try await recorder.renderMovie(
            scene: controller.scene,
            camera: camera,
            plan: plan,
            watermark: pro ? nil : "Livo 3D",
            prepareFrame: { frame in
                player.apply(at: plan.sampleTime(frame: frame))
                controller.updatePhysics(at: Double(frame) / Double(plan.fps))
                framing.position(camera, frame: frame)
            },
            progress: progress
        )
    }
}

/// Scout the whole dance so the camera can pull back before a wide pose.
@MainActor
private struct MovieFraming {
    private struct Shot {
        let center: SIMD3<Float>
        let direction: SIMD3<Float>
        var distance: Float
    }

    private let shots: [Shot]

    init(
        controller: CharacterSceneController,
        player: VRMAnimationPlayer,
        plan: DanceMoviePlan
    ) async throws {
        var poses: [(min: SIMD3<Float>, max: SIMD3<Float>)] = []
        let height = controller.modelHeight
        for index in 0..<plan.frameCount {
            if index.isMultiple(of: 12) {
                try Task.checkCancellation()
                await Task.yield()
            }
            player.apply(at: plan.sampleTime(frame: index))
            guard var bounds = controller.posedBounds() else { throw RecordingError.sceneUnavailable }
            // Joint positions exclude the crown and the soles.
            bounds.max.y += height * 0.13
            bounds.min.y -= height * 0.05
            poses.append(bounds)
        }
        controller.resetToRestPose()
        player.rebase()

        // Smooth the subject's path in both directions to avoid lag and footstep bobbing.
        let centers = Self.smooth(poses.map { ($0.min + $0.max) * 0.5 }, fps: plan.fps)
        var path: [Shot] = []
        for (index, pose) in poses.enumerated() {
            let fraction = Float(index) / Float(plan.frameCount - 1)
            let angle = -0.16 * cos(.pi * fraction)
            let center = centers[index]
            let half = simd_max(pose.max - center, center - pose.min)
            let projected = SIMD3(
                half.x * cos(angle) + half.z * abs(sin(angle)),
                max(half.y, height * 0.55),
                half.z * cos(angle) + half.x * abs(sin(angle))
            )
            let distance = controller.distance(
                forHalfExtent: projected,
                aspect: controller.viewportAspect,
                margin: 1.08,
                fieldOfView: 42
            )
            guard distance.isFinite, distance > 0 else { throw RecordingError.sceneUnavailable }
            path.append(Shot(center: center, direction: SIMD3(sin(angle), 0, cos(angle)), distance: distance))
        }

        // Limit the dolly speed in both directions. Only increase distances so every
        // frame still fits, including the frame with the widest arm span.
        let step = height * 0.65 / Float(plan.fps)
        for index in 1..<path.count {
            path[index].distance = max(path[index].distance, path[index - 1].distance - step)
        }
        for index in (0..<(path.count - 1)).reversed() {
            path[index].distance = max(path[index].distance, path[index + 1].distance - step)
        }
        shots = path
        controller.placeCamera(
            center: path[0].center,
            distance: path[0].distance,
            fieldOfView: 42
        )
        controller.fitBackdrop()
    }

    private static func smooth(_ centers: [SIMD3<Float>], fps: Int) -> [SIMD3<Float>] {
        var result = centers
        let weight = 1 - exp(-4.0 / Float(fps))
        for index in 1..<result.count {
            let previous = result[index - 1]
            result[index] = previous + (result[index] - previous) * weight
        }
        for index in (0..<(result.count - 1)).reversed() {
            let next = result[index + 1]
            result[index] = next + (result[index] - next) * weight
        }
        return result
    }

    func position(_ camera: SCNNode, frame: Int) {
        let shot = shots[frame]
        camera.simdPosition = shot.center + shot.direction * shot.distance
        camera.look(at: SCNVector3(shot.center))
        camera.camera?.focusDistance = CGFloat(shot.distance)
    }
}
