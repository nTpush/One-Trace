import CoreGraphics
import SceneKit
import SwiftUI
import simd

/// 展台背景的像素映射：plinth.jpg 为 1080×1805，按 scaledToFill 精确对齐 3D 落位与投影
private struct PlinthLayout: Equatable {
    let viewSize: CGSize
    let displayW: CGFloat
    let displayH: CGFloat
    let offsetX: CGFloat
    let offsetY: CGFloat

    init(viewSize: CGSize) {
        self.viewSize = viewSize
        let photoW: CGFloat = 1080
        let photoH: CGFloat = 1805
        let s = max(viewSize.width / photoW, viewSize.height / photoH)
        displayW = photoW * s
        displayH = photoH * s
        offsetX = (viewSize.width - displayW) / 2
        offsetY = (viewSize.height - displayH) / 2
    }

    func point(u: CGFloat, v: CGFloat) -> CGPoint {
        CGPoint(x: offsetX + u * displayW, y: offsetY + v * displayH)
    }

    /// 展台顶面四角（后左、后右、前右、前左），用于把影子裁在台面上
    var topPolygon: [CGPoint] {
        [
            point(u: 0.236, v: 0.640),
            point(u: 0.884, v: 0.657),
            point(u: 0.806, v: 0.688),
            point(u: 0.116, v: 0.668)
        ]
    }

    /// 线雕落位：顶面中央略偏后，给向右前方拖出的柔影留出台面
    var anchor: CGPoint { point(u: 0.495, v: 0.658) }
}

/// 同一根单线被安放在展台上的动态观看页：相机固定，只绕线自身竖轴旋转，松手缓归正面
struct Ink3DView: View {
    let data: Line3DData
    let onClose: () -> Void

    private var plinthImage: Image {
        if let path = Bundle.main.path(forResource: "plinth", ofType: "jpg"),
           let ui = UIImage(contentsOfFile: path) {
            return Image(uiImage: ui)
        }
        return Image("plinth")
    }

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()

            GeometryReader { geo in
                let layout = PlinthLayout(viewSize: geo.size)
                ZStack {
                    plinthImage
                        .resizable()
                        .scaledToFill()
                        .frame(width: layout.displayW, height: layout.displayH)
                        .position(
                            x: layout.offsetX + layout.displayW / 2,
                            y: layout.offsetY + layout.displayH / 2
                        )
                        .clipped()

                    Ink3DSceneView(data: data, layout: layout)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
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
    let layout: PlinthLayout

    func makeCoordinator() -> Coordinator { Coordinator(data: data, layout: layout) }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        container.isOpaque = false
        let coordinator = context.coordinator
        let shadow = coordinator.shadowView
        let scene = coordinator.sceneView
        shadow.translatesAutoresizingMaskIntoConstraints = false
        scene.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(shadow)
        container.addSubview(scene)
        NSLayoutConstraint.activate([
            shadow.topAnchor.constraint(equalTo: container.topAnchor),
            shadow.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            shadow.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            shadow.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            scene.topAnchor.constraint(equalTo: container.topAnchor),
            scene.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scene.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scene.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        context.coordinator.update(layout: layout, size: layout.viewSize)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.update(layout: layout, size: layout.viewSize)
    }

    final class Coordinator: NSObject {
        let sceneView = SCNView()
        let shadowView = PlinthShadowView()
        let scene = SCNScene()
        let camera = SCNCamera()
        let cameraNode = SCNNode()
        let pivot = SCNNode()
        let pan = UIPanGestureRecognizer()

        private let data: Line3DData
        /// 底部搭到台面后的路径点
        private let planted: [SIMD3<Float>]
        private var layout: PlinthLayout
        private var scale: CGFloat = 600
        private var camX: CGFloat = 0
        private var camY: CGFloat = 0
        private var distance: CGFloat = 12

        private var targetYaw: CGFloat = 0
        private var yaw: CGFloat = 0
        private var lastInteraction: TimeInterval = 0
        private var lastShadowYaw: CGFloat = .greatestFiniteMagnitude
        private var displayLink: CADisplayLink?

        init(data: Line3DData, layout: PlinthLayout) {
            self.data = data
            self.layout = layout
            self.planted = Self.plant(data: data)
            super.init()
            setupScene()
            pan.addTarget(self, action: #selector(handlePan(_:)))
            sceneView.scene = scene
            sceneView.backgroundColor = .clear
            sceneView.isOpaque = false
            shadowView.backgroundColor = .clear
            shadowView.isOpaque = false
            sceneView.antialiasingMode = .multisampling4X
            sceneView.isUserInteractionEnabled = true
            sceneView.addGestureRecognizer(pan)
            shadowView.isUserInteractionEnabled = false
            shadowView.configure(points: planted, bounds: data.bounds, layout: layout)
            displayLink = CADisplayLink(target: self, selector: #selector(tick))
            displayLink?.add(to: .main, forMode: .common)
        }

        deinit { displayLink?.invalidate() }

        func update(layout: PlinthLayout, size: CGSize) {
            self.layout = layout
            guard size.width > 1, size.height > 1 else { return }
            let b = data.bounds
            // 主体分量与 A4 海报相近：宽约 60% 屏宽、高约 40% 屏高
            let s = min(size.width * 0.52 / b.width, size.height * 0.34 / b.height)
            scale = s
            let halfFov: CGFloat = 9 * .pi / 180
            distance = (size.height / 2) / tan(halfFov) / s
            let anchor = layout.anchor
            camX = b.midX - (anchor.x - size.width / 2) / s
            camY = b.minY + (anchor.y - size.height / 2) / s
            cameraNode.position = SCNVector3(Float(camX), Float(camY), Float(distance))

            pivot.position = SCNVector3(Float(b.midX), Float(b.minY), 0)
            shadowView.configure(
                points: planted, bounds: b, layout: layout,
                scale: s, camX: camX, camY: camY, distance: distance,
                pivot: CGPoint(x: b.midX, y: b.minY)
            )
        }

        private func setupScene() {
            camera.usesOrthographicProjection = false
            camera.fieldOfView = 18
            cameraNode.camera = camera
            scene.rootNode.addChildNode(cameraNode)
            scene.rootNode.addChildNode(pivot)

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.intensity = 1.20
            ambient.color = UIColor.white
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)

            // 与照片左上柔光同向；投影由 PlinthShadowView 按台面透视单独绘制
            let key = SCNLight()
            key.type = .directional
            key.intensity = 0.45
            key.color = UIColor.white
            let keyNode = SCNNode()
            keyNode.light = key
            keyNode.position = SCNVector3(-1.6, 1.8, 2.2)
            scene.rootNode.addChildNode(keyNode)

            let fill = SCNLight()
            fill.type = .directional
            fill.intensity = 0.16
            fill.color = UIColor.white
            let fillNode = SCNNode()
            fillNode.light = fill
            fillNode.position = SCNVector3(1.8, -0.4, 1.5)
            scene.rootNode.addChildNode(fillNode)

            let material = SCNMaterial()
            material.diffuse.contents = UIColor(white: 0.08, alpha: 1)
            material.specular.contents = UIColor(white: 0.02, alpha: 1)
            material.shininess = 0
            material.lightingModel = .lambert
            material.isDoubleSided = true

            let geometry = makeInkGeometry(points: planted, widths: data.widths)
            geometry.materials = [material]
            let ink = SCNNode(geometry: geometry)
            ink.position = SCNVector3(-Float(data.bounds.midX), -Float(data.bounds.minY), 0)
            pivot.addChildNode(ink)
        }

        /// 底部约 16% 的路径压平、轻微铺开并贴近台面，过渡沿路径平滑
        private static func plant(data: Line3DData) -> [SIMD3<Float>] {
            let b = data.bounds
            let band = max(0.05, b.height * 0.16)
            var out = data.positions
            var weights: [Float] = []
            for p in out {
                let t = max(0, min(1, 1 - (CGFloat(p.y) - b.minY) / band))
                weights.append(Float(t * t * (3 - 2 * t)))
            }
            let smoothW = smooth(weights, radius: 10)
            for i in 0..<out.count {
                let w = smoothW[i]
                let p = out[i]
                let x = Float(b.midX) + (p.x - Float(b.midX)) * (1 + 0.07 * w)
                let y = p.y * (1 - w) + Float(b.minY) * w
                let z = p.z * (1 - w) * 0.4
                out[i] = SIMD3<Float>(x, y, z)
            }
            return out
        }

        private static func smooth(_ values: [Float], radius: Int) -> [Float] {
            let n = values.count
            guard n > 2, radius > 0 else { return values }
            var weights: [Float] = []
            for k in -radius...radius {
                weights.append(exp(-Float(k * k) / (2 * Float(radius) * Float(radius) / 3)))
            }
            let total = weights.reduce(0, +)
            var result = [Float](repeating: 0, count: n)
            for i in 0..<n {
                var sum: Float = 0
                for (offset, w) in weights.enumerated() {
                    let j = min(n - 1, max(0, i + offset - radius))
                    sum += values[j] * w
                }
                result[i] = sum / total
            }
            return result
        }

        /// 沿变宽单线扫出一根哑光墨管；截面 6 边，约一万面，离线即时生成
        private func makeInkGeometry(points: [SIMD3<Float>], widths: [CGFloat]) -> SCNGeometry {
            let n = points.count
            let radial = 6
            var vertices: [SCNVector3] = []
            var normals: [SCNVector3] = []
            vertices.reserveCapacity(n * radial)
            normals.reserveCapacity(n * radial)

            for i in 0..<n {
                let p = points[i]
                let prev = points[max(0, i - 1)]
                let next = points[min(n - 1, i + 1)]
                var tangent = next - prev
                if simd_length(tangent) < 1e-6 { tangent = SIMD3<Float>(0, 1, 0) }
                tangent = simd_normalize(tangent)
                var ref = SIMD3<Float>(0, 0, 1)
                if abs(simd_dot(tangent, ref)) > 0.92 { ref = SIMD3<Float>(0, 1, 0) }
                let normal = simd_normalize(simd_cross(tangent, ref))
                let binormal = simd_normalize(simd_cross(tangent, normal))

                let widthRatio = widths[i] / 1.15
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
            lastInteraction = CACurrentMediaTime()
        }

        @objc private func tick() {
            let idle = CACurrentMediaTime() - lastInteraction > 1.1
            if idle { targetYaw *= 0.985 }
            let easing: CGFloat = idle ? 0.022 : 0.18
            yaw += (targetYaw - yaw) * easing
            pivot.eulerAngles = SCNVector3(0, Float(yaw), 0)
            if abs(yaw - lastShadowYaw) > 0.012 {
                lastShadowYaw = yaw
                shadowView.setNeedsDisplay()
            }
        }

        private func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            min(high, max(low, value))
        }
    }
}

/// 台面上的柔影：把旋转后的线按左上光向投影到台面平面，再裁在照片台面轮廓里
private final class PlinthShadowView: UIView {
    private var points: [SIMD3<Float>] = []
    private var inkBounds: CGRect = .zero
    private var layout: PlinthLayout?
    private var scale: CGFloat = 1
    private var camX: CGFloat = 0
    private var camY: CGFloat = 0
    private var distance: CGFloat = 12
    private var pivot: CGPoint = .zero
    private var yaw: CGFloat = 0

    func configure(points: [SIMD3<Float>], bounds: CGRect, layout: PlinthLayout,
                   scale: CGFloat = 1, camX: CGFloat = 0, camY: CGFloat = 0,
                   distance: CGFloat = 12, pivot: CGPoint = .zero) {
        self.points = points
        self.inkBounds = bounds
        self.layout = layout
        self.scale = scale
        self.camX = camX
        self.camY = camY
        self.distance = distance
        self.pivot = pivot
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let layout, let ctx = UIGraphicsGetCurrentContext(),
              points.count > 2, distance > 0 else { return }
        let c = cos(yaw), s = sin(yaw)
        let floorY = Float(inkBounds.minY)
        // 左上光：影向右后方拖，高度越高越淡越软
        let lx: CGFloat = 0.42, ly: CGFloat = -0.86, lz: CGFloat = -0.28

        func screenPoint(_ p: SIMD3<Float>) -> CGPoint {
            let dx = CGFloat(p.x) - pivot.x
            let dz = CGFloat(p.z)
            let rx = pivot.x + dx * c + dz * s
            let ry = p.y
            let rz = -dx * s + dz * c
            let t = CGFloat((ry - floorY) / (-Float(ly)))
            let sx = rx + lx * t
            let sz = rz + lz * t
            let persp = distance / (distance - sz)
            return CGPoint(
                x: rect.width / 2 + (sx - camX) * scale * persp,
                y: rect.height / 2 - (CGFloat(floorY) - camY) * scale * persp + sz * scale * 0.14
            )
        }

        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)

        // 裁到照片里展台顶面，影子不会飘到墙面或地面
        let poly = layout.topPolygon
        ctx.beginPath()
        ctx.move(to: poly[0])
        for p in poly.dropFirst() { ctx.addLine(to: p) }
        ctx.closePath()
        ctx.clip()

        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        // 三遍叠画模拟柔化：宽而淡在外，细而实在内
        for pass in 0..<3 {
            let blur: CGFloat = [14, 6, 2][pass]
            let alpha: CGFloat = [0.006, 0.011, 0.018][pass]
            for i in 1..<points.count {
                let p = points[i]
                let height = max(0, min(1, (CGFloat(p.y) - inkBounds.minY) / max(0.01, inkBounds.height)))
                let a = alpha * (1 - 0.72 * height)
                ctx.setStrokeColor(CGColor(red: 0.10, green: 0.10, blue: 0.10, alpha: a))
                ctx.setLineWidth(blur + height * 4)
                ctx.move(to: screenPoint(points[i - 1]))
                ctx.addLine(to: screenPoint(p))
                ctx.strokePath()
            }
        }

        // 线底与台面的接触影
        let anchor = layout.anchor
        let rx = max(18, inkBounds.width * scale * 0.32)
        let ry = max(4, rx * 0.10)
        let colors = [
            CGColor(red: 0.08, green: 0.08, blue: 0.08, alpha: 0.07),
            CGColor(red: 0.08, green: 0.08, blue: 0.08, alpha: 0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            ctx.saveGState()
            ctx.translateBy(x: anchor.x, y: anchor.y + 2)
            ctx.scaleBy(x: 1, y: ry / rx)
            ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 0,
                                   endCenter: .zero, endRadius: rx, options: [])
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }
}
