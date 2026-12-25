import CoreGraphics
import Foundation

/// 核心：删减 → 桥接 → 欧拉式单条连续路径 → 变宽笔迹
public enum SingleLineBuilder {

    public struct SingleLineResult: Sendable {
        public let path: [CGPoint]
        public let bridgeRanges: [Range<Int>]
        public let widths: [CGFloat]
    }

    /// 由 Vision 语义分区生成五官与脸廓曲线（按分区内顺序连接）
    public static func landmarkContours(face: FaceInfo?) -> [Contour] {
        guard let face = face else { return [] }
        let orderedRegions = ["faceContour", "leftEyebrow", "rightEyebrow",
                              "leftEye", "rightEye", "outerLips", "innerLips",
                              "noseCrest", "nose"]
        var out: [Contour] = []
        for region in orderedRegions {
            let pts = face.landmarks
                .filter { $0.region == region }
                .sorted { $0.regionIndex < $1.regionIndex }
                .map(\.point)
            if pts.count >= 3 {
                out.append(Contour(points: pts, significance: 1.0))
            }
        }
        return out
    }

    // MARK: - 1. 删减：保留显著轮廓，同时确保五官分区有对应线条

    public static func reduce(
        contours: [Contour],
        face: FaceInfo?,
        reduction: Double
    ) -> [Contour] {
        guard !contours.isEmpty else { return [] }
        let r = max(0, min(1, reduction))
        // 轮廓总量可达数千条，固定上限会让滑杆失效；改为按保留比例非线性映射到有效笔画区间
        let maxKeep = min(380, max(40, Int(round(Double(contours.count) * 0.09))))
        let minKeep = min(maxKeep, 28)
        let t = 1.0 - r
        let target = max(
            minKeep,
            min(contours.count, Int(round(Double(minKeep) + Double(maxKeep - minKeep) * pow(t, 1.5))))
        )
        let faceBox = face?.boundingBox
        func rank(_ c: Contour) -> Double {
            let lengthBonus = 1.0 + min(1.0, Double(c.points.count) / 28.0) * 0.65
            var proximity = 1.0
            if let box = faceBox, let center = centroid(c.points) {
                let expanded = box.insetBy(dx: -box.width * 0.45, dy: -box.height * 0.45)
                proximity = expanded.contains(center) ? 1.55 : 0.55
            }
            return c.significance * lengthBonus * proximity
        }
        let sortedIndices = contours.indices.sorted { rank(contours[$0]) > rank(contours[$1]) }
        var chosenIndices = Set(sortedIndices.prefix(target))
        var chosen = sortedIndices.prefix(target).map { contours[$0] }

        // 五官锚点：保证每个语义分区附近至少有轮廓
        if let face = face {
            let keyRegions = ["leftEye", "rightEye", "leftEyebrow", "rightEyebrow",
                              "nose", "outerLips", "faceContour"]
            for region in keyRegions {
                let pts = face.landmarks.filter { $0.region == region }.map(\.point)
                guard let center = centroid(pts) else { continue }
                if chosen.contains(where: { minDistance(from: center, to: $0.points) < 55 }) { continue }
                if let best = contours.indices.min(by: {
                    minDistance(from: center, to: contours[$0].points) <
                    minDistance(from: center, to: contours[$1].points)
                }), chosenIndices.insert(best).inserted {
                    chosen.append(contours[best])
                }
            }
        }
        return chosen
    }

    // MARK: - 2. 桥接 + 2-opt 顺序优化：得到一条不抬笔的连续路径

    public static func build(
        contours: [Contour],
        face: FaceInfo?,
        lineWidth: CGFloat
    ) -> SingleLineResult {
        guard !contours.isEmpty else {
            return SingleLineResult(path: [], bridgeRanges: [], widths: [])
        }
        // 过滤过短轮廓，避免噪点
        let usable = Array(contours.filter { $0.points.count >= 2 }.sorted { $0.significance > $1.significance }.prefix(400))
        guard !usable.isEmpty else {
            return SingleLineResult(path: [], bridgeRanges: [], widths: [])
        }

        // 起点：靠近额头 / 脸廓上方
        let startAnchor = face?.landmarks
            .filter { $0.region == "faceContour" || $0.region == "leftEyebrow" || $0.region == "rightEyebrow" }
            .map(\.point)
            .min { $0.y < $1.y }

        var order = [Int](0..<usable.count)
        if let anchor = startAnchor {
            order.sort { a, b in
                dist(anchor, usable[a].points[0]) + dist(anchor, usable[a].points.last!) <
                dist(anchor, usable[b].points[0]) + dist(anchor, usable[b].points.last!)
            }
        }
        // 贪心最近邻排序
        var ordered: [Int] = [order.removeFirst()]
        while !order.isEmpty {
            let lastEnd = endpoint(of: usable[ordered.last!], fromStart: false)
            var bestIdx = 0, bestCost = CGFloat.greatestFiniteMagnitude
            for (k, ci) in order.enumerated() {
                let c = usable[ci]
                let cost = min(dist(lastEnd, c.points[0]), dist(lastEnd, c.points.last!))
                if cost < bestCost { bestCost = cost; bestIdx = k }
            }
            ordered.append(order.remove(at: bestIdx))
        }
        // 2-opt 优化桥接总长：只计算受影响的局部边，复杂度 O(k²)
        order = ordered
        if order.count > 2 && order.count <= 220 {
            var improved = true
            var passes = 0
            while improved && passes < 4 {
                improved = false
                passes += 1
                for i in 0..<(order.count - 2) {
                    for j in (i + 2)..<order.count {
                        let a = usable[order[i]], b = usable[order[i + 1]]
                        let c = usable[order[j]], dIndex = j + 1 < order.count ? order[j + 1] : nil
                        let before = min(dist(a.points.last!, b.points[0]), dist(a.points.last!, b.points.last!))
                            + (dIndex.map { min(dist(c.points.last!, usable[$0].points[0]), dist(c.points.last!, usable[$0].points.last!)) } ?? 0)
                        let after = min(dist(a.points.last!, c.points[0]), dist(a.points.last!, c.points.last!))
                            + (dIndex.map { min(dist(b.points.last!, usable[$0].points[0]), dist(b.points.last!, usable[$0].points.last!)) } ?? 0)
                        if after < before - 0.5 {
                            order = Array(order[0...i]) + Array(order[(i + 1)...j].reversed()) + Array(order[(j + 1)...])
                            improved = true
                        }
                    }
                }
            }
            ordered = order
        }

        // 拼装：为每条轮廓选择朝向，使桥接最短，再以贝塞尔桥接
        var path: [CGPoint] = []
        var bridgeRanges: [Range<Int>] = []
        var currentEnd = endpoint(of: usable[ordered[0]], fromStart: false)
        path.append(contentsOf: usable[ordered[0]].points)

        for idx in 1..<ordered.count {
            let c = usable[ordered[idx]]
            let forwardDist = dist(currentEnd, c.points[0])
            let reverseDist = dist(currentEnd, c.points.last!)
            let oriented = forwardDist <= reverseDist ? c.points : Array(c.points.reversed())
            let bridge = cubicBridge(from: currentEnd, to: oriented[0], previous: path)
            if !bridge.isEmpty {
                let start = path.count
                path.append(contentsOf: bridge)
                bridgeRanges.append(start..<path.count)
            }
            path.append(contentsOf: oriented)
            currentEnd = oriented.last!
        }

        // 轻平滑，保留端点
        path = smooth(path, strength: 0.18)
        let widths = pressureWidths(path: path, bridges: bridgeRanges, base: lineWidth)
        return SingleLineResult(path: path, bridgeRanges: bridgeRanges, widths: widths)
    }

    // MARK: - 3. 变宽笔迹：起细 → 行重 → 收锋

    public static func pressureWidths(
        path: [CGPoint], bridges: [Range<Int>], base: CGFloat
    ) -> [CGFloat] {
        let n = path.count
        guard n > 2 else { return [CGFloat](repeating: base, count: n) }
        var cumulative: [CGFloat] = [0]
        for i in 1..<n { cumulative.append(cumulative[i - 1] + dist(path[i - 1], path[i])) }
        let total = max(1, cumulative[n - 1])
        var bridgeMask = [Bool](repeating: false, count: n)
        for r in bridges { for i in r { if i < n { bridgeMask[i] = true } } }

        var widths = [CGFloat](repeating: base, count: n)
        for i in 0..<n {
            let t = cumulative[i] / total
            let swell = pow(Float(sin(Double.pi * Double(t))), 0.85)
            let curvature = curvatureFactor(path, at: i)
            var w = base * (0.14 + 1.45 * CGFloat(swell)) * (1.0 + 0.85 * curvature)
            if bridgeMask[i] { w *= 0.38 }
            widths[i] = max(0.22, w)
        }
        return widths
    }

    // MARK: - Helpers

    private static func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private static func centroid(_ pts: [CGPoint]) -> CGPoint? {
        guard !pts.isEmpty else { return nil }
        let sx = pts.reduce(0) { $0 + $1.x }
        let sy = pts.reduce(0) { $0 + $1.y }
        return CGPoint(x: sx / CGFloat(pts.count), y: sy / CGFloat(pts.count))
    }

    private static func minDistance(from p: CGPoint, to pts: [CGPoint]) -> CGFloat {
        pts.map { dist(p, $0) }.min() ?? CGFloat.greatestFiniteMagnitude
    }

    private static func endpoint(of c: Contour, fromStart: Bool) -> CGPoint {
        fromStart ? c.points[0] : c.points[c.points.count - 1]
    }

    private static func cubicBridge(from a: CGPoint, to b: CGPoint, previous: [CGPoint]) -> [CGPoint] {
        let d = dist(a, b)
        if d < 2.5 { return [] }
        var t1 = CGPoint(x: 1, y: 0)
        if previous.count >= 2 {
            let p = previous[previous.count - 2]
            let dx = a.x - p.x, dy = a.y - p.y
            let len = hypot(dx, dy)
            if len > 0.01 { t1 = CGPoint(x: dx / len, y: dy / len) }
        }
        let handle = min(d * 0.42, 42)
        let c1 = CGPoint(x: a.x + t1.x * handle, y: a.y + t1.y * handle)
        let c2 = CGPoint(x: b.x - t1.x * handle * 0.6, y: b.y - t1.y * handle * 0.6)
        let steps = max(4, min(18, Int(d / 5)))
        var out: [CGPoint] = []
        for s in 1..<steps {
            let t = CGFloat(s) / CGFloat(steps)
            let u = 1 - t
            let x = u*u*u*a.x + 3*u*u*t*c1.x + 3*u*t*t*c2.x + t*t*t*b.x
            let y = u*u*u*a.y + 3*u*u*t*c1.y + 3*u*t*t*c2.y + t*t*t*b.y
            out.append(CGPoint(x: x, y: y))
        }
        return out
    }

    private static func smooth(_ pts: [CGPoint], strength: CGFloat) -> [CGPoint] {
        guard pts.count > 3 else { return pts }
        var out = pts
        for i in 1..<(pts.count - 1) {
            let avg = CGPoint(
                x: (pts[i - 1].x + pts[i].x * 2 + pts[i + 1].x) / 4,
                y: (pts[i - 1].y + pts[i].y * 2 + pts[i + 1].y) / 4
            )
            out[i] = CGPoint(
                x: pts[i].x + (avg.x - pts[i].x) * strength,
                y: pts[i].y + (avg.y - pts[i].y) * strength
            )
        }
        return out
    }

    private static func curvatureFactor(_ pts: [CGPoint], at i: Int) -> CGFloat {
        guard i > 1 && i < pts.count - 2 else { return 0 }
        let a = pts[i - 1], b = pts[i], c = pts[i + 1]
        let v1 = CGPoint(x: b.x - a.x, y: b.y - a.y)
        let v2 = CGPoint(x: c.x - b.x, y: c.y - b.y)
        let l1 = hypot(v1.x, v1.y), l2 = hypot(v2.x, v2.y)
        if l1 < 0.01 || l2 < 0.01 { return 0 }
        let cosv = max(-1, min(1, (v1.x * v2.x + v1.y * v2.y) / (l1 * l2)))
        return min(1, acos(cosv) / CGFloat.pi)
    }
}
