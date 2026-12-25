// Renders the shipping VRMA tracks with the same joint mapping and player used by the studio.
// Build instructions are in tools/README.md. The tool never modifies models or motion files.
import AppKit
import SceneKit

@MainActor
private final class DanceArt {
    enum Failure: Error {
        case noMetal, missingRig, invalidClip, invalidPose, encodingFailed
    }

    // The first six entries also get a short sequence for the transparent home list.
    private static let featured = [
        "Armada": "Erika_Archer",
        "Belly_Dance": "Peasant_Girl",
        "Booty_Hip_Hop_Dance": "VRM_2",
        "Au_To_Role": "Remy",
        "Breakdance_Swipes": "Vanguard_By_T._Choonyung",
        "Hip_Hop_Dancing": "Y_Bot"
    ]

    private static let alternateModels = [
        "Capoeira": "VRM_5",
        "Capoeira_1": "Erika_Archer",
        "Dancing_Twerk": "Y_Bot",
        "Dancing_Twerk_1": "X_Bot",
        "Flair": "Vanguard_By_T._Choonyung",
        "Troca_1": "Remy"
    ]

    private let renderer: SCNRenderer
    private let models: URL
    private let output: URL
    private let names: [String]
    private let camera = SCNNode()

    init(models: URL, output: URL) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw Failure.noMetal }
        renderer = SCNRenderer(device: device, options: nil)
        self.models = models
        self.output = output
        // Keep the Mutant rig out of the rotation after visible distortion on wide arm sweeps.
        names = try FileManager.default.contentsOfDirectory(at: models, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "scn" && $0.lastPathComponent != "Mutant.scn" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted()
        guard !names.isEmpty else { throw Failure.missingRig }
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.automaticallyAdjustsZRange = true
        renderer.pointOfView = camera
    }

    func render(_ url: URL) throws {
        let id = url.deletingPathExtension().lastPathComponent
        // Stable assignment for new dances, independent of the order of command-line arguments.
        let index = id.utf8.reduce(0) { ($0 * 31 + Int($1)) % names.count }
        let model = Self.featured[id] ?? Self.alternateModels[id] ?? names[index]
        let scene = SCNScene()
        let modelURL = models.appendingPathComponent(model + ".scn")
        let source = try SCNScene(url: modelURL, options: [.convertToYUp: false])
        let root = source.rootNode
        root.removeAllAnimations()
        root.enumerateChildNodes { node, _ in node.removeAllAnimations() }
        scene.rootNode.addChildNode(root)

        let bones = MixamoBoneMap.humanoid.compactMapValues {
            root.childNode(withName: $0, recursively: true)
        }
        guard let head = bones["head"], let foot = bones["leftFoot"], let hips = bones["hips"],
              let left = bones["leftShoulder"], let right = bones["rightShoulder"] else {
            throw Failure.missingRig
        }
        let up = simd_normalize(head.simdWorldPosition - hips.simdWorldPosition)
        let forward = simd_normalize(simd_cross(left.simdWorldPosition - right.simdWorldPosition, up))
        root.simdOrientation = simd_quatf(simd_float3x3(simd_cross(up, forward), up, forward)).inverse
        let height = simd_distance(head.simdWorldPosition, foot.simdWorldPosition)
        guard height.isFinite, height > 0 else { throw Failure.missingRig }
        guard let clip = VRMAnimationClip.load(url), clip.duration > 0,
              let player = VRMAnimationPlayer(clip: clip, root: root, bone: { bones[$0] }) else {
            throw Failure.invalidClip
        }

        addLights(to: scene)
        scene.rootNode.addChildNode(camera)
        renderer.scene = scene
        defer {
            camera.removeFromParentNode()
            renderer.scene = nil
        }
        let time = signatureTime(player, bones: bones, height: height)
        let padding: Float = model == "The_Boss" ? 0.34 : 0.24
        try frame(player, bones: bones, times: [time], height: height, headroom: padding)
        try write("cover_\(id)", width: 540)

        if Self.featured[id] != nil {
            // Use one camera for the whole gesture so the dancer remains in frame without jitter.
            let duration = min(1.2, clip.duration)
            let start = max(0, min(time - duration / 2, clip.duration - duration))
            let times = (0..<10).map { start + Float($0) * duration / 9 }
            try frame(player, bones: bones, times: times, height: height, headroom: padding)
            for (index, sample) in times.enumerated() {
                player.apply(at: sample)
                try write("gesture_\(id)_\(index)", width: 210)
            }
        }
        print(id, model)
    }

    private func signatureTime(
        _ player: VRMAnimationPlayer,
        bones: [String: SCNNode],
        height: Float
    ) -> Float {
        var best: Float = -.infinity
        var chosen: Float = 0
        for frame in 0..<36 {
            let time = Float(frame) / 36 * player.duration
            player.apply(at: time)
            func point(_ name: String) -> SIMD2<Float> {
                let p = bones[name]?.simdWorldPosition ?? .zero
                return SIMD2(p.x, p.y) / height
            }
            let left = point("leftHand")
            let right = point("rightHand")
            let face = point("head")
            let facing = point("leftUpperArm").x - point("rightUpperArm").x
            let feet = simd_distance(point("leftFoot"), point("rightFoot"))
            let clearFace = min(0.2, min(simd_distance(face, left), simd_distance(face, right)))
            let score = 2 * facing + 0.7 * feet + simd_distance(left, right)
                + 0.7 * abs(left.y - right.y) + 2 * clearFace
            if score > best {
                best = score
                chosen = time
            }
        }
        return chosen
    }

    private func frame(
        _ player: VRMAnimationPlayer,
        bones: [String: SCNNode],
        times: [Float],
        height: Float,
        headroom: Float
    ) throws {
        var low = SIMD3<Float>(repeating: .infinity)
        var high = SIMD3<Float>(repeating: -.infinity)
        for time in times {
            player.apply(at: time)
            for (name, node) in bones {
                let position = node.simdWorldPosition
                let margin = SIMD3<Float>(repeating: height * (name == "head" ? headroom : 0.085))
                low = simd_min(low, position - margin)
                high = simd_max(high, position + margin)
            }
        }
        let center = (high + low) / 2
        let extent = high - low
        let scale = max(extent.y, extent.x * 1.28)
        guard scale.isFinite, scale > 0 else { throw Failure.invalidPose }
        camera.camera?.orthographicScale = Double(scale * 0.54)
        camera.simdPosition = center + SIMD3(0, 0, 4 * height)
    }

    private func addLights(to scene: SCNScene) {
        func add(_ type: SCNLight.LightType, power: CGFloat, pitch: Float = 0, yaw: Float = 0) {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = type
            node.light?.intensity = power
            node.simdEulerAngles = SIMD3(pitch, yaw, 0)
            scene.rootNode.addChildNode(node)
        }
        add(.ambient, power: 450)
        add(.directional, power: 720, pitch: -0.45, yaw: -0.5)
        add(.directional, power: 540, pitch: -0.3, yaw: 2.3)
    }

    private func write(_ name: String, width: Int) throws {
        let size = CGSize(width: width, height: width * 23 / 18)
        let image = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            throw Failure.encodingFailed
        }
        try png.write(to: output.appendingPathComponent(name + ".png"), options: .atomic)
    }
}

@main
struct RenderDanceArt {
    @MainActor static func main() throws {
        let arguments = CommandLine.arguments
        guard arguments.count >= 4 else {
            print("Usage: render_dance_art <model directory> <output directory> <clip.vrma> ...")
            exit(2)
        }
        let art = try DanceArt(
            models: URL(fileURLWithPath: arguments[1], isDirectory: true),
            output: URL(fileURLWithPath: arguments[2], isDirectory: true)
        )
        for path in arguments.dropFirst(3) {
            try autoreleasepool { try art.render(URL(fileURLWithPath: path)) }
        }
    }
}
