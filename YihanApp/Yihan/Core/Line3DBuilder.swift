import CoreGraphics
import Foundation
import simd

/// 由既有单线点列抬升出的浅浮雕三维墨线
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

        // 1) 椭球基础起伏 + 语义区域微抬；深度刻意压浅，保留「一根线」而不是 3D 人脸模型
        var rawZ: [CGFloat] = []
        rawZ.reserveCapacity(xy.count)
        for p in xy {
            var bestDist2: CGFloat = .greatestFiniteMagnitude
            var bestRegion = ""
            for lm in normalizedLandmarks {
                let dx = p.x - lm.x
                let dy = p.y - lm.y
                let d2 = dx * dx + dy * dy
                if d2 < bestDist2 {
                    bestDist2 = d2
                    bestRegion = lm.region
                }
            }
            let proximity = bestDist2 < 0.0016 ? 1.0 : max(0, 1 - sqrt(bestDist2) / 0.13)

            let u = p.x / rx
            let v = p.y / ry
            let bulge = sqrt(max(0, 1 - u * u - v * v))
            var z: CGFloat = 0.20 * bulge

            let semantic: CGFloat
            switch bestRegion {
            case "noseCrest", "nose": semantic = 0.105
            case "outerLips", "innerLips": semantic = 0.055
            case "leftEyebrow", "rightEyebrow": semantic = 0.05
            case "medianLine": semantic = 0.04
            case "faceContour": semantic = -0.03
            default: semantic = 0
            }
            z += semantic * proximity

            // 肩颈自然退后，避免转侧时出现生硬的前凸
            if p.y < -0.52 {
                z -= 0.06 * min(1, (-p.y - 0.52) / 0.55)
            }
            rawZ.append(z)
        }

        // 2) 沿路径做高斯平滑，消除最近邻语义切换带来的折痕
        let z = smooth(rawZ, radius: 10)

        let widths = SingleLineBuilder.pressureWidths(
            path: path, bridges: result.bridgeRanges, base: lineWidth
        )
        var bridgeMask = [Bool](repeating: false, count: path.count)
        for range in result.bridgeRanges {
            for i in range where i < bridgeMask.count { bridgeMask[i] = true }
        }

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

    private static func smooth(_ values: [CGFloat], radius: Int) -> [CGFloat] {
        let n = values.count
        guard n > 2, radius > 0 else { return values }
        var weights: [CGFloat] = []
        var total: CGFloat = 0
        for k in -radius...radius {
            let w = exp(-CGFloat(k * k) / (2 * CGFloat(radius) * CGFloat(radius) / 3))
            weights.append(w)
            total += w
        }
        var out = [CGFloat](repeating: 0, count: n)
        for i in 0..<n {
            var sum: CGFloat = 0
            for (offset, w) in weights.enumerated() {
                let j = min(n - 1, max(0, i + offset - radius))
                sum += values[j] * w
            }
            out[i] = sum / total
        }
        return out
    }
}
