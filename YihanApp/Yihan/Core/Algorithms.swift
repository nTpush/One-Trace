import CoreGraphics
import Foundation

/// 四种算法的实现与统一入口
public enum YihanPipeline {

    public static func run(
        image: CGImage,
        algorithm: AlgorithmKind,
        params: ProcessingParams = ProcessingParams()
    ) async throws -> PipelineResult {
        let t0 = Date()

        let gray = try EdgeContourExtractor.grayscale(from: image)
        let tGray = Date()

        let rawFace = try? await LandmarkDetector.detect(in: image)
        let face = rawFace.map { scaleFace($0, by: gray.scale) }
        let tFace = Date()

        let full = EdgeContourExtractor.contours(gray: gray, detail: 62, smooth: 45)
        let tEdge = Date()

        let semantic = SingleLineBuilder.landmarkContours(face: face)
        let reduced = SingleLineBuilder.reduce(contours: full + semantic, face: face, reduction: params.reduction)
        let single = SingleLineBuilder.build(contours: reduced, face: face, lineWidth: params.lineWidth)
        let tLine = Date()

        var segments: [InkSegment] = []
        var triangles: [[CGPoint]] = []
        var hatchLines: [(CGPoint, CGPoint, CGFloat)] = []

        switch algorithm {
        case .singleLine:
            segments = [InkSegment(
                points: single.path, widths: single.widths, opacity: 1.0, isBridge: false
            )]

        case .topology:
            let pts = deduplicate(topologyPoints(face: face, contours: reduced), minDist: 12)
            triangles = delaunay(pts)
            if ProcessInfo.processInfo.environment["YIHAN_DEBUG"] != nil {
                print("[dbg] topology pts=\(pts.count) tris=\(triangles.count)")
            }
            var seen = Set<String>()
            for tri in triangles {
                for k in 0..<3 {
                    let a = tri[k], b = tri[(k + 1) % 3]
                    let key = edgeKey(a, b)
                    if seen.insert(key).inserted {
                        segments.append(InkSegment(
                            points: [a, b], widths: [0.95, 0.95], opacity: 0.85, isBridge: false
                        ))
                    }
                }
            }

        case .hatching:
            for c in reduced {
                segments.append(InkSegment(
                    points: c.points,
                    widths: [CGFloat](repeating: params.lineWidth * 0.7, count: c.points.count),
                    opacity: 0.95, isBridge: false
                ))
            }
            hatchLines = buildHatching(gray: gray, face: face, strength: params.hatching)

        case .facets:
            let pts = deduplicate(topologyPoints(face: face, contours: reduced), minDist: 12)
            triangles = delaunay(pts)
        }

        return PipelineResult(
            imageSize: CGSize(width: gray.width, height: gray.height),
            face: face,
            fullContours: full,
            reducedContours: reduced,
            singlePath: single.path,
            bridgeRanges: single.bridgeRanges,
            segments: segments,
            triangles: triangles,
            hatchLines: hatchLines,
            grayscale: gray.pixels,
            grayWidth: gray.width,
            grayHeight: gray.height,
            algorithm: algorithm,
            timing: [
                "灰度": tGray.timeIntervalSince(t0) * 1000,
                "关键点": tFace.timeIntervalSince(tGray) * 1000,
                "轮廓": tEdge.timeIntervalSince(tFace) * 1000,
                "单线": tLine.timeIntervalSince(tEdge) * 1000,
                "总计": Date().timeIntervalSince(t0) * 1000
            ]
        )
    }

    // MARK: - 坐标换算

    private static func scaleFace(_ face: FaceInfo, by scale: CGFloat) -> FaceInfo {
        let scaled = face.landmarks.map { lm in
            Landmark(
                index: lm.index, region: lm.region, regionIndex: lm.regionIndex,
                point: CGPoint(x: lm.point.x * scale, y: lm.point.y * scale),
                label: lm.label
            )
        }
        return FaceInfo(
            boundingBox: face.boundingBox.applying(CGAffineTransform(scaleX: scale, y: scale)),
            roll: face.roll, yaw: face.yaw, pitch: face.pitch,
            revision: face.revision, landmarks: scaled
        )
    }

    // MARK: - 点线拓扑 / 几何切面取点

    private static func topologyPoints(face: FaceInfo?, contours: [Contour]) -> [CGPoint] {
        var pts: [CGPoint] = face?.landmarks.map(\.point) ?? []
        for c in contours {
            let stride = max(1, c.points.count / 6)
            var i = 0
            while i < c.points.count {
                pts.append(c.points[i])
                i += stride
            }
        }
        return pts
    }

    private static func deduplicate(_ points: [CGPoint], minDist: CGFloat) -> [CGPoint] {
        var out: [CGPoint] = []
        let d2 = minDist * minDist
        for p in points {
            if out.contains(where: { ($0.x - p.x) * ($0.x - p.x) + ($0.y - p.y) * ($0.y - p.y) < d2 }) { continue }
            out.append(p)
        }
        return out
    }

    private static func edgeKey(_ a: CGPoint, _ b: CGPoint) -> String {
        let p1 = (Int(a.x.rounded()), Int(a.y.rounded()))
        let p2 = (Int(b.x.rounded()), Int(b.y.rounded()))
        return p1 < p2 ? "\(p1)-\(p2)" : "\(p2)-\(p1)"
    }

    // MARK: - Bowyer-Watson Delaunay 三角剖分

    private struct Triangle {
        let a, b, c: CGPoint
        func contains(_ p: CGPoint) -> Bool {
            let d1 = cross(a, b, p), d2 = cross(b, c, p), d3 = cross(c, a, p)
            let hasNeg = d1 < 0 || d2 < 0 || d3 < 0
            let hasPos = d1 > 0 || d2 > 0 || d3 > 0
            return !(hasNeg && hasPos)
        }
        var circumcircle: (center: CGPoint, r2: CGFloat) {
            let d = 2 * (a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y))
            if abs(d) < 1e-6 { return (a, CGFloat.greatestFiniteMagnitude) }
            let a2 = a.x * a.x + a.y * a.y
            let b2 = b.x * b.x + b.y * b.y
            let c2 = c.x * c.x + c.y * c.y
            let ux = (a2 * (b.y - c.y) + b2 * (c.y - a.y) + c2 * (a.y - b.y)) / d
            let uy = (a2 * (c.x - b.x) + b2 * (a.x - c.x) + c2 * (b.x - a.x)) / d
            let center = CGPoint(x: ux, y: uy)
            return (center, (a.x - ux) * (a.x - ux) + (a.y - uy) * (a.y - uy))
        }
    }

    private static func cross(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> CGFloat {
        (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    }

    private static func delaunay(_ points: [CGPoint]) -> [[CGPoint]] {
        guard points.count >= 3 else { return [] }
        let minX = points.map(\.x).min()!, maxX = points.map(\.x).max()!
        let minY = points.map(\.y).min()!, maxY = points.map(\.y).max()!
        let dx = max(1, maxX - minX), dy = max(1, maxY - minY)
        let dmax = max(dx, dy) * 20
        let midx = (minX + maxX) / 2, midy = (minY + maxY) / 2
        let p1 = CGPoint(x: midx - dmax, y: midy - dmax)
        let p2 = CGPoint(x: midx, y: midy + dmax * 2)
        let p3 = CGPoint(x: midx + dmax, y: midy - dmax)
        var triangles = [Triangle(a: p1, b: p2, c: p3)]

        for p in points {
            var bad: [Triangle] = []
            var good: [Triangle] = []
            for t in triangles {
                let cc = t.circumcircle
                let d2 = (p.x - cc.center.x) * (p.x - cc.center.x) + (p.y - cc.center.y) * (p.y - cc.center.y)
                if d2 <= cc.r2 { bad.append(t) } else { good.append(t) }
            }
            var edges: [(CGPoint, CGPoint)] = []
            for t in bad {
                edges.append((t.a, t.b))
                edges.append((t.b, t.c))
                edges.append((t.c, t.a))
            }
            var counts: [String: Int] = [:]
            var unique: [(CGPoint, CGPoint)] = []
            for (u, v) in edges {
                let key = edgeKey(u, v)
                if let c = counts[key] {
                    if c == 1 { unique.removeAll { edgeKey($0.0, $0.1) == key } }
                } else {
                    counts[key] = 1
                    unique.append((u, v))
                }
            }
            for (u, v) in unique {
                good.append(Triangle(a: u, b: v, c: p))
            }
            triangles = good
        }
        return triangles.filter { t in
            ![p1, p2, p3].contains(where: { t.a == $0 || t.b == $0 || t.c == $0 })
        }.map { [$0.a, $0.b, $0.c] }
    }

    // MARK: - 钢笔排线

    private static func buildHatching(
        gray: EdgeContourExtractor.GrayImage, face: FaceInfo?, strength: Double
    ) -> [(CGPoint, CGPoint, CGFloat)] {
        if strength <= 0 { return [] }
        let w = gray.width, h = gray.height
        // 只覆盖人物区域（脸部外扩 + 颈肩），避免背景成块铺灰
        let region = face?.boundingBox.insetBy(
            dx: -(face?.boundingBox.width ?? 0) * 0.55,
            dy: -(face?.boundingBox.height ?? 0) * 0.75
        ) ?? CGRect(x: 0, y: 0, width: w, height: h)
        let spacing = 11.0 - strength * 4.5
        let tone = 108 + strength * 55
        let angle = -0.68
        let cos = CGFloat(cos(angle)), sin = CGFloat(sin(angle))
        let nx = -sin, ny = cos
        let diag = CGFloat(hypot(Double(w), Double(h)))
        let cx = CGFloat(w) / 2, cy = CGFloat(h) / 2
        var lines: [(CGPoint, CGPoint, CGFloat)] = []

        var offset = -diag / 2
        while offset <= diag / 2 {
            var runStart: CGFloat? = nil
            var darkest: CGFloat = 0
            var t = -diag / 2
            while t <= diag / 2 {
                let x = cx + nx * offset + cos * t
                let y = cy + ny * offset + sin * t
                var lit: UInt8 = 255
                if x >= 0 && y >= 0 && x < CGFloat(w) && y < CGFloat(h)
                    && region.contains(CGPoint(x: x, y: y)) {
                    lit = gray.pixels[Int(y) * w + Int(x)]
                }
                let d = lit < Int(tone) ? CGFloat(tone - Double(lit)) / CGFloat(tone) : 0
                if d > 0.14 {
                    if runStart == nil { runStart = t }
                    darkest = max(darkest, d)
                } else if let s = runStart {
                    if t - s > 4 {
                        lines.append((
                            CGPoint(x: cx + nx * offset + cos * s, y: cy + ny * offset + sin * s),
                            CGPoint(x: cx + nx * offset + cos * (t - 3), y: cy + ny * offset + sin * (t - 3)),
                            min(0.55, 0.08 + darkest * 0.45)
                        ))
                    }
                    runStart = nil; darkest = 0
                }
                t += 3
            }
            if let s = runStart, diag / 2 - s > 4 {
                lines.append((
                    CGPoint(x: cx + nx * offset + cos * s, y: cy + ny * offset + sin * s),
                    CGPoint(x: cx + nx * offset + cos * (diag / 2), y: cy + ny * offset + sin * (diag / 2)),
                    min(0.55, 0.08 + darkest * 0.45)
                ))
            }
            offset += spacing
        }
        return lines
    }
}
