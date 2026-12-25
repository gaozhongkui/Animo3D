// Render card portraits from the original rig, independently of the full-body CDN thumbnails.
// swift tools/render_portraits.swift Animo3D/Res/portraits assets_src/characters/*.scn

import AppKit
import SceneKit

struct PortraitRenderer {
    let renderer: SCNRenderer
    let size = CGSize(width: 768, height: 768)

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw RenderError.metalUnavailable
        }
        renderer = SCNRenderer(device: device, options: nil)
    }

    enum RenderError: Error {
        case metalUnavailable, invalidSkeleton, pngEncoding
    }

    func render(model: URL, destination: URL) throws {
        let scene = SCNScene()
        let source = try SCNScene(url: model, options: [.convertToYUp: false])
        let root = source.rootNode
        scene.rootNode.addChildNode(root)
        root.removeAllAnimations()
        root.enumerateChildNodes { node, _ in
            node.removeAllAnimations()
        }
        let name = model.deletingPathExtension().lastPathComponent
        let camera = try framePortrait(root, name: name)
        scene.rootNode.addChildNode(camera)
        addLights(to: scene)
        renderer.scene = scene
        renderer.pointOfView = camera
        defer {
            renderer.pointOfView = nil
            renderer.scene = nil
        }
        let image = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            throw RenderError.pngEncoding
        }
        let output = destination.appendingPathComponent("portrait_\(name).png")
        try png.write(to: output, options: .atomic)
        print(output.lastPathComponent, png.count)
    }

    private func framePortrait(_ root: SCNNode, name: String) throws -> SCNNode {
        func bone(_ name: String) throws -> SCNNode {
            guard let node = root.childNode(withName: "mixamorig_" + name, recursively: true) else {
                throw RenderError.invalidSkeleton
            }
            return node
        }

        let hips = try bone("Hips")
        let head = try bone("Head")
        let foot = try bone("LeftFoot")
        let shoulders = try bone("LeftShoulder").simdWorldPosition - bone("RightShoulder").simdWorldPosition
        let up = simd_normalize(head.simdWorldPosition - hips.simdWorldPosition)
        let forward = simd_normalize(simd_cross(shoulders, up))
        let right = simd_normalize(simd_cross(up, forward))
        root.simdOrientation = simd_quatf(simd_float3x3(right, up, forward)).inverse

        // Offset the shoulders and turn back towards the lens instead of using the bind pose.
        let poses: [String: (yaw: Float, tilt: Float, bentArm: String)] = [
            "Erika_Archer": (-0.39, -0.04, "Right"),
            "Mutant": (0.35, 0.03, ""),
            "Peasant_Girl": (0.28, 0.09, "Left"),
            "Remy": (-0.36, 0.08, "Left"),
            "The_Boss": (0.18, -0.07, ""),
            "VRM_3": (-0.1, -0.12, ""),
            "VRM_4": (0.08, 0.06, ""),
            "VRM_6": (0.19, -0.04, "Right"),
            "VRM_7": (-0.21, 0.05, ""),
            "Vanguard_By_T._Choonyung": (-0.23, -0.02, "Right"),
            "X_Bot": (0.38, -0.08, "Left"),
            "Y_Bot": (-0.32, 0.06, "Right")
        ]
        let variant = Int(name.suffix(1)) ?? 0
        let yaw: Float = variant.isMultiple(of: 2) ? -0.29 : 0.29
        let pose = poses[name] ?? (yaw: yaw, tilt: yaw * 0.28, bentArm: yaw > 0 ? "Left" : "Right")
        root.simdOrientation = simd_quatf(angle: pose.yaw, axis: SIMD3(0, 1, 0)) * root.simdOrientation
        let turn = simd_quatf(angle: -pose.yaw * 0.78, axis: SIMD3<Float>(0, 1, 0))
        let tilt = simd_quatf(angle: pose.tilt, axis: SIMD3<Float>(0, 0, 1))
        head.simdWorldOrientation = tilt * turn * head.simdWorldOrientation

        for side in ["Left", "Right"] {
            let arm = try bone(side + "Arm")
            let elbow = try bone(side + "ForeArm")
            let hand = try bone(side + "Hand")
            let sign: Float = side == "Left" ? 1 : -1
            let bent = side == pose.bentArm
            aim(arm, child: elbow, towards: SIMD3(sign * (bent ? 0.56 : 0.21), -1, bent ? -0.20 : 0))
            if bent {
                aim(elbow, child: hand, towards: SIMD3(-sign * 0.58, -0.56, 0.54))
            }
        }

        let height = head.simdWorldPosition.y - foot.simdWorldPosition.y
        guard height > 0 else { throw RenderError.invalidSkeleton }
        // Head bones mark the neck. Leave extra room for tall hair, helmets and stylized heads.
        let drop: Float
        switch name {
        case "The_Boss": drop = -0.015
        case "Peasant_Girl": drop = 0.035
        case "Vanguard_By_T._Choonyung": drop = 0.045
        default: drop = name.hasPrefix("VRM_") ? 0.055 : 0.09
        }
        let center = head.simdWorldPosition - SIMD3<Float>(0, height * drop, 0)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.zNear = Double(height) * 0.01
        camera.camera?.zFar = Double(height) * 10
        camera.camera?.fieldOfView = name == "The_Boss" ? 30 : 25
        camera.simdPosition = center + SIMD3<Float>(0, 0.06, 1.24) * height
        camera.simdLook(at: center)
        return camera
    }

    private func aim(_ joint: SCNNode, child: SCNNode, towards target: SIMD3<Float>) {
        let direction = simd_normalize(child.simdWorldPosition - joint.simdWorldPosition)
        let rotation = simd_quatf(from: direction, to: simd_normalize(target))
        joint.simdWorldOrientation = rotation * joint.simdWorldOrientation
    }

    private func addLights(to scene: SCNScene) {
        func light(_ type: SCNLight.LightType, intensity: CGFloat, pitch: Float = 0, yaw: Float = 0) {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = type
            node.light?.intensity = intensity
            node.simdEulerAngles = SIMD3<Float>(pitch, yaw, 0)
            scene.rootNode.addChildNode(node)
        }

        light(.ambient, intensity: 430)
        light(.directional, intensity: 750, pitch: -0.45, yaw: -0.5)
        light(.directional, intensity: 560, pitch: -0.3, yaw: 2.3)
    }
}

let arguments = CommandLine.arguments
guard arguments.count >= 3 else {
    print("Usage: render_portraits <output-directory> <model.scn> [model.scn ...]")
    exit(2)
}
let destination = URL(fileURLWithPath: arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
let renderer = try PortraitRenderer()
var failed = false
for path in arguments.dropFirst(2) {
    autoreleasepool {
        do {
            try renderer.render(model: URL(fileURLWithPath: path), destination: destination)
        } catch {
            print("Failed to render \(path): \(error)")
            failed = true
        }
    }
}
exit(failed ? 1 : 0)
