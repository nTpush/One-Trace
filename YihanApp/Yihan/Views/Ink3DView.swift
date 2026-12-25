import SceneKit
import SwiftUI
import simd

/// 同一根单线在浅三维空间中的观看页：拖拽旋转，松手缓归正面；不另存 3D 文件
struct Ink3DView: View {
    let data: Line3DData
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            StudioBackdrop()

            Ink3DSceneView(data: data)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                TopBar(title: "立体一痕", index: "05 / 06",
                       backLabel: "返回海报", onBack: onClose)
                Spacer()
                Text("拖动旋转 · 松手归正")
                    .font(Theme.quoteFont)
                    .tracking(3)
                    .foregroundColor(Theme.muted)
                    .padding(.bottom, Theme.bottomPadding)
            }
        }
        .preferredColorScheme(.light)
        .navigationBarHidden(true)
    }
}

private struct Ink3DSceneView: UIViewRepresentable {
    let data: Line3DData

    func makeCoordinator() -> Coordinator { Coordinator(data: data) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.scene = context.coordinator.scene
        view.antialiasingMode = .multisampling4X
        view.isUserInteractionEnabled = true
        view.addGestureRecognizer(context.coordinator.pan)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        let coordinator = context.coordinator
        uiView.scene = coordinator.scene
        let aspect: CGFloat = max(0.3, uiView.bounds.width / max(1, uiView.bounds.height))
        let b: CGRect = data.bounds
        let needHeight: CGFloat = (b.height + 0.36) * 1.16
        let needWidth: CGFloat = (b.width + 0.34) * 1.16 / aspect
        let visibleHeight: CGFloat = max(needHeight, needWidth)
        // 18° 视场、长焦透视：按画面高度反推相机距离，留出与海报相近的主体分量
        let halfFov: CGFloat = 9 * .pi / 180
        let distance: CGFloat = (visibleHeight / 2) / tan(halfFov) / 1.55 + 0.35
        coordinator.cameraNode.position = SCNVector3(Float(b.midX), Float(b.midY), Float(distance))
    }

    final class Coordinator: NSObject {
        let scene = SCNScene()
        let camera = SCNCamera()
        let cameraNode = SCNNode()
        let pivot = SCNNode()
        let pan = UIPanGestureRecognizer()

        private var targetYaw: CGFloat = 0
        private var targetPitch: CGFloat = 0
        private var yaw: CGFloat = 0
        private var pitch: CGFloat = 0
        private var lastInteraction: TimeInterval = 0
        private var displayLink: CADisplayLink?

        init(data: Line3DData) {
            super.init()
            setup(data: data)
            pan.addTarget(self, action: #selector(handlePan(_:)))
            displayLink = CADisplayLink(target: self, selector: #selector(tick))
            displayLink?.add(to: .main, forMode: .common)
        }

        deinit { displayLink?.invalidate() }

        private func setup(data: Line3DData) {
            camera.usesOrthographicProjection = false
            camera.fieldOfView = 18
            cameraNode.camera = camera
            cameraNode.position = SCNVector3(data.bounds.midX, data.bounds.midY, 6)
            scene.rootNode.addChildNode(cameraNode)
            scene.rootNode.addChildNode(pivot)

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.intensity = 1.15
            ambient.color = UIColor.white
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)

            let key = SCNLight()
            key.type = .directional
            key.intensity = 0.55
            key.color = UIColor.white
            let keyNode = SCNNode()
            keyNode.light = key
            keyNode.position = SCNVector3(1.4, 1.8, 3)
            scene.rootNode.addChildNode(keyNode)

            let fill = SCNLight()
            fill.type = .directional
            fill.intensity = 0.18
            fill.color = UIColor.white
            let fillNode = SCNNode()
            fillNode.light = fill
            fillNode.position = SCNVector3(-1.8, -0.5, 1.5)
            scene.rootNode.addChildNode(fillNode)

            let material = SCNMaterial()
            material.diffuse.contents = UIColor(white: 0.08, alpha: 1)
            material.specular.contents = UIColor(white: 0.02, alpha: 1)
            material.shininess = 0
            material.lightingModel = .lambert
            material.isDoubleSided = true

            let geometry = makeInkGeometry(data: data)
            geometry.materials = [material]
            pivot.addChildNode(SCNNode(geometry: geometry))
        }

        /// 沿变宽单线扫出一根哑光墨管；截面 6 边，约一万面，离线即时生成
        private func makeInkGeometry(data: Line3DData) -> SCNGeometry {
            let pts = data.positions
            let n = pts.count
            let radial = 6
            var vertices: [SCNVector3] = []
            var normals: [SCNVector3] = []
            vertices.reserveCapacity(n * radial)
            normals.reserveCapacity(n * radial)

            for i in 0..<n {
                let p = pts[i]
                let prev = pts[max(0, i - 1)]
                let next = pts[min(n - 1, i + 1)]
                var tangent = next - prev
                if simd_length(tangent) < 1e-6 { tangent = SIMD3<Float>(0, 1, 0) }
                tangent = simd_normalize(tangent)
                var ref = SIMD3<Float>(0, 0, 1)
                if abs(simd_dot(tangent, ref)) > 0.92 { ref = SIMD3<Float>(0, 1, 0) }
                let normal = simd_normalize(simd_cross(tangent, ref))
                let binormal = simd_normalize(simd_cross(tangent, normal))

                let widthRatio = data.widths[i] / 1.15
                let radius = max(0.0010, min(0.0085, 0.0024 * widthRatio))
                for k in 0..<radial {
                    let theta = 2 * Float.pi * Float(k) / Float(radial)
                    let dir = normal * cos(theta) + binormal * sin(theta)
                    let v = p + dir * Float(radius)
                    vertices.append(SCNVector3(v.x, v.y, v.z))
                    normals.append(SCNVector3(dir.x, dir.y, dir.z))
                }
            }

            var indices: [Int32] = []
            indices.reserveCapacity((n - 1) * radial * 6)
            for i in 0..<(n - 1) {
                for k in 0..<radial {
                    let a = i * radial + k
                    let b = i * radial + (k + 1) % radial
                    let c = (i + 1) * radial + k
                    let d = (i + 1) * radial + (k + 1) % radial
                    indices.append(contentsOf: [Int32(a), Int32(b), Int32(c),
                                                Int32(b), Int32(d), Int32(c)])
                }
            }

            return SCNGeometry(
                sources: [SCNGeometrySource(vertices: vertices),
                          SCNGeometrySource(normals: normals)],
                elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
            )
        }

        @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
            let t = gesture.translation(in: gesture.view)
            gesture.setTranslation(.zero, in: gesture.view)
            targetYaw = clamp(targetYaw + t.x * 0.0045, -0.70, 0.70)
            targetPitch = clamp(targetPitch - t.y * 0.0045, -0.44, 0.44)
            lastInteraction = CACurrentMediaTime()
        }

        @objc private func tick() {
            let idle = CACurrentMediaTime() - lastInteraction > 1.1
            if idle {
                targetYaw *= 0.985
                targetPitch *= 0.985
            }
            let easing: CGFloat = idle ? 0.022 : 0.18
            yaw += (targetYaw - yaw) * easing
            pitch += (targetPitch - pitch) * easing
            pivot.eulerAngles = SCNVector3(Float(pitch), Float(yaw), 0)
        }

        private func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            min(high, max(low, value))
        }
    }
}
