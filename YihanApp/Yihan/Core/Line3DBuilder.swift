import CoreGraphics
import Foundation
import simd

/// 由既有单线点列抬升出的立体雕塑墨线；x/y 始终与原海报路径一致
public struct Line3DData: Sendable {
    /// 归一化世界坐标：人脸高约 1.0，原点在人脸中心，y 向上，z 朝向观者
    public let positions: [SIMD3<Float>]
    /// 对应的变宽笔迹（像素基准）
    public let widths: [CGFloat]
    /// 是否属于提笔游丝
    public let bridgeMask: [Bool]
    /// 平面外接框（世界坐标，y 向上）
    public let bounds: CGRect
}

/// 只用 Vision 语义分区与几何椭球推深度，不引入模型、不联网
public enum Line3DBuilder {
    public static func build(from result: PipelineResult, lineWidth: CGFloat = 1.15) -> Line3DData? {
        let path = result.singlePath
        guard path.count >= 2 else { return nil }

        let face = result.face
        let box = face?.boundingBox ?? fallbackBounds(path)
        let cx = box.midX
        let cy = box.midY
        let scale = max(1, box.height)
        let rx = min(0.60, max(0.28, (box.width / scale) * 0.52))
        let ry: CGFloat = 0.56

        let xy = path.map {
            CGPoint(x: ($0.x - cx) / scale, y: (cy - $0.y) / scale)
        }
        let landmarks = face?.landmarks ?? []
        let normalizedLandmarks = landmarks.map {
            (x: ($0.point.x - cx) / scale, y: (cy - $0.point.y) / scale, region: $0.region)
        }

        var bridgeMask = [Bool](repeating: false, count: path.count)
        for range in result.bridgeRanges {
            for i in range where i < bridgeMask.count { bridgeMask[i] = true }
        }

        // 1) 保留原始 x/y，只构造雕塑厚度：前庭隆起、轮廓背卷、五官前凸。
        //    深度范围接近一个脸高，而不是把平面线稿浅浅浮起。
        var rawZ: [CGFloat] = []
        rawZ.reserveCapacity(xy.count)
        for p in xy {
            var totalWeight: CGFloat = 0
            var noseWeight: CGFloat = 0
            var lipWeight: CGFloat = 0
            var browWeight: CGFloat = 0
            var eyeWeight: CGFloat = 0
            var medianWeight: CGFloat = 0
            var contourWeight: CGFloat = 0
            let sigma: CGFloat = 0.125
            for lm in normalizedLandmarks {
                let dx = p.x - lm.x
                let dy = p.y - lm.y
                let w = exp(-(dx * dx + dy * dy) / (2 * sigma * sigma))
                totalWeight += w
                switch lm.region {
                case "noseCrest", "nose": noseWeight += w
                case "outerLips", "innerLips": lipWeight += w
                case "leftEyebrow", "rightEyebrow": browWeight += w
                case "leftEye", "rightEye", "leftPupil", "rightPupil": eyeWeight += w
                case "medianLine": medianWeight += w
                case "faceContour": contourWeight += w
                default: break
                }
            }
            let normalizer = max(0.000001, totalWeight)
            let confidence = min(1, totalWeight * 1.5)
            let nose = noseWeight / normalizer * confidence
            let lips = lipWeight / normalizer * confidence
            let brows = browWeight / normalizer * confidence
            let eyes = eyeWeight / normalizer * confidence
            let median = medianWeight / normalizer * confidence
            let contour = contourWeight / normalizer * confidence

            let u = p.x / rx
            let v = p.y / ry
            let radius = sqrt(u * u + v * v)
            let bulge = pow(max(0, 1 - radius * radius), 0.55)
            let backWrap = 0.18 * pow(min(1.25, radius), 1.25)
            var z = 0.44 * bulge - backWrap
            z += 0.20 * nose + 0.10 * lips + 0.075 * brows
            z += 0.020 * eyes + 0.030 * median - 0.12 * contour

            // 中央颈部略向前，外侧肩颈退后，侧视时不再是一块等厚平板。
            if p.y < -0.48 {
                let t = min(1, (-p.y - 0.48) / 0.55)
                let entry = min(1, (-p.y - 0.48) / 0.28)
                let neck = exp(-pow(p.x / (rx * 0.42), 2))
                let outer = min(1, abs(p.x) / (rx * 1.2))
                z += 0.13 * neck * entry - 0.12 * t - 0.10 * t * outer
            }
            rawZ.append(z)
        }

        // 2) 只在连续笔段内平滑，避免跨提笔连接把远近五官的深度混在一起。
        let z = smooth(rawZ, radius: 20, bridges: bridgeMask)

        let widths = SingleLineBuilder.pressureWidths(
            path: path, bridges: result.bridgeRanges, base: lineWidth
        )

        let positions = zip(xy, z).map {
            SIMD3<Float>(Float($0.0.x), Float($0.0.y), Float($0.1))
        }

        let minX = xy.map(\.x).min() ?? -0.5
        let maxX = xy.map(\.x).max() ?? 0.5
        let minY = xy.map(\.y).min() ?? -0.5
        let maxY = xy.map(\.y).max() ?? 0.5
        let bounds = CGRect(
            x: minX, y: minY,
            width: max(0.01, maxX - minX),
            height: max(0.01, maxY - minY)
        )

        return Line3DData(
            positions: positions,
            widths: widths,
            bridgeMask: bridgeMask,
            bounds: bounds
        )
    }

    private static func fallbackBounds(_ path: [CGPoint]) -> CGRect {
        let xs = path.map(\.x), ys = path.map(\.y)
        let minX = xs.min() ?? 0, maxX = xs.max() ?? 1
        let minY = ys.min() ?? 0, maxY = ys.max() ?? 1
        return CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
    }

    private static func smooth(_ values: [CGFloat], radius: Int, bridges: [Bool]) -> [CGFloat] {
        let n = values.count
        guard n > 2, radius > 0 else { return values }
        var segment = 0
        var segmentIDs = [Int](repeating: 0, count: n)
        for i in 1..<n {
            if bridges[i] || bridges[i - 1] { segment += 1 }
            segmentIDs[i] = segment
        }
        var weights: [CGFloat] = []
        for k in -radius...radius {
            weights.append(exp(-CGFloat(k * k) / (2 * CGFloat(radius) * CGFloat(radius) / 3)))
        }
        var out = [CGFloat](repeating: 0, count: n)
        for i in 0..<n {
            var sum: CGFloat = 0
            var total: CGFloat = 0
            for (offset, w) in weights.enumerated() {
                let j = min(n - 1, max(0, i + offset - radius))
                guard segmentIDs[j] == segmentIDs[i] else { continue }
                sum += values[j] * w
                total += w
            }
            out[i] = sum / max(0.000001, total)
        }
        return out
    }
}
