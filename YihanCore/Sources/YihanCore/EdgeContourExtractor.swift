import CoreGraphics
import Foundation

/// 本地边缘与轮廓提取：灰度归一化 → 保边平滑 → Sobel/Canny → Moore 追踪 → RDP 简化
public enum EdgeContourExtractor {

    public struct GrayImage: Sendable {
        public let pixels: [UInt8]
        public let width: Int
        public let height: Int
        public let scale: CGFloat
    }

    public static func grayscale(from image: CGImage, maxDimension: Int = 960) throws -> GrayImage {
        let sw = image.width, sh = image.height
        let scale = min(1.0, CGFloat(maxDimension) / CGFloat(max(sw, sh)))
        let w = max(1, Int(round(CGFloat(sw) * scale)))
        let h = max(1, Int(round(CGFloat(sh) * scale)))
        let cs = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: w, space: cs, bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { throw YihanError.invalidImage }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { throw YihanError.invalidImage }
        var pixels = Array(UnsafeBufferPointer(
            start: data.assumingMemoryBound(to: UInt8.self),
            count: w * h
        ))
        stretch(&pixels)
        return GrayImage(pixels: pixels, width: w, height: h, scale: scale)
    }

    private static func stretch(_ pixels: inout [UInt8]) {
        var hist = [UInt32](repeating: 0, count: 256)
        for v in pixels { hist[Int(v)] += 1 }
        let n = pixels.count
        var acc: UInt32 = 0
        var lo = 0, hi = 255
        for i in 0..<256 {
            acc += hist[i]
            if lo == 0 && acc >= UInt32(Double(n) * 0.02) { lo = i }
            if acc >= UInt32(Double(n) * 0.98) { hi = i; break }
        }
        let low = min(lo, 60)
        let high = max(hi, 190)
        let k = 255.0 / Double(max(1, high - low))
        for i in 0..<pixels.count {
            let v = (Double(pixels[i]) - Double(low)) * k
            pixels[i] = UInt8(max(0, min(255, Int(v.rounded()))))
        }
    }

    private static func gaussianBlur(_ src: [UInt8], w: Int, h: Int, radius: Int) -> [Float] {
        var f = [Float](repeating: 0, count: w * h)
        for i in 0..<w * h { f[i] = Float(src[i]) }
        if radius <= 0 { return f }
        var weights = [Float](repeating: 0, count: radius * 2 + 1)
        let sigma = Float(radius) * 0.6 + 0.4
        var sum: Float = 0
        for k in -radius...radius {
            let v = Float(exp(-Double(k * k) / (2 * Double(sigma) * Double(sigma))))
            weights[k + radius] = v
            sum += v
        }
        for i in 0..<weights.count { weights[i] /= sum }

        var tmp = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            let row = y * w
            for x in 0..<w {
                var acc: Float = 0
                for k in -radius...radius {
                    let xx = max(0, min(w - 1, x + k))
                    acc += f[row + xx] * weights[k + radius]
                }
                tmp[row + x] = acc
            }
        }
        var out = [Float](repeating: 0, count: w * h)
        for x in 0..<w {
            for y in 0..<h {
                var acc: Float = 0
                for k in -radius...radius {
                    let yy = max(0, min(h - 1, y + k))
                    acc += tmp[yy * w + x] * weights[k + radius]
                }
                out[y * w + x] = acc
            }
        }
        return out
    }

    public static func contours(
        gray: GrayImage,
        detail: Double = 0.62,
        smooth: Double = 0.45
    ) -> [Contour] {
        let w = gray.width, h = gray.height, n = w * h
        let radius = Int(((smooth / 100.0) * 2.8).rounded())
        let blurred = gaussianBlur(gray.pixels, w: w, h: h, radius: radius)

        var mag = [Float](repeating: 0, count: n)
        var dir = [UInt8](repeating: 0, count: n)
        var maxMag: Float = 0
        for y in 1..<(h - 1) {
            let r0 = (y - 1) * w, r1 = y * w, r2 = (y + 1) * w
            for x in 1..<(w - 1) {
                let a = blurred[r0 + x - 1], b = blurred[r0 + x], c = blurred[r0 + x + 1]
                let d = blurred[r1 + x - 1],                  f = blurred[r1 + x + 1]
                let g = blurred[r2 + x - 1], k = blurred[r2 + x], l = blurred[r2 + x + 1]
                let sx = -a + c - 2 * d + 2 * f - g + l
                let sy = -a - 2 * b - c + g + 2 * k + l
                let m = Float(hypot(Double(sx), Double(sy)))
                let idx = r1 + x
                mag[idx] = m
                if m > maxMag { maxMag = m }
                var q = Int(round(atan2(Double(sy), Double(sx)) / (Double.pi / 4)))
                if q < 0 { q += 4 }
                dir[idx] = UInt8(q & 3)
            }
        }

        // 非极大值抑制
        var nms = [Float](repeating: 0, count: n)
        for y in 1..<(h - 1) {
            let row = y * w
            for x in 1..<(w - 1) {
                let i = row + x
                let m = mag[i]
                if m <= 0 { continue }
                let d = dir[i]
                var a: Float = 0, b: Float = 0
                switch d {
                case 0: a = mag[i - 1]; b = mag[i + 1]
                case 2: a = mag[i - w]; b = mag[i + w]
                case 1: a = mag[i - w + 1]; b = mag[i + w - 1]
                default: a = mag[i - w - 1]; b = mag[i + w + 1]
                }
                if m > a && m > b { nms[i] = m }
                else if m == a && m > b && (i % 2 == 0) { nms[i] = m }
                else if m == b && m > a && (i % 2 == 1) { nms[i] = m }
            }
        }

        // 自适应阈值：取非零梯度幅值的 85 分位数，避免极端单点或曝光差异带来的误判
        var hist = [Int](repeating: 0, count: 256)
        var nzCount = 0
        for v in nms where v > 0 {
            let b = min(255, Int(v / max(1, maxMag) * 255))
            hist[b] += 1
            nzCount += 1
        }
        var acc = 0
        let target = max(1, Int(Double(nzCount) * 0.85))
        var p85 = maxMag
        for b in 0..<256 {
            acc += hist[b]
            if acc >= target {
                p85 = Float(b) / 255.0 * maxMag
                break
            }
        }
        let high = max(12, p85 * Float(0.52 + (1.0 - detail / 100.0) * 0.32))
        let low = high * 0.42
        if ProcessInfo.processInfo.environment["YIHAN_DEBUG"] != nil {
            let nz = nms.reduce(0) { $0 + ($1 > 0 ? 1 : 0) }
            print("[dbg] maxMag=\(maxMag) p85=\(p85) high=\(high) low=\(low) nmsNonzero=\(nz)")
        }
        var edge = [UInt8](repeating: 0, count: n)
        var stack = [Int]()
        stack.reserveCapacity(n / 4)
        for i in 0..<n {
            let m = nms[i]
            if m >= high { edge[i] = 2; stack.append(i) }
            else if m >= low { edge[i] = 1 }
        }
        while let idx = stack.popLast() {
            let x = idx % w, y = idx / w
            for dy in -1...1 {
                let yy = y + dy
                if yy < 0 || yy >= h { continue }
                for dx in -1...1 {
                    let xx = x + dx
                    if xx < 0 || xx >= w { continue }
                    let ni = yy * w + xx
                    if edge[ni] == 1 {
                        edge[ni] = 2
                        stack.append(ni)
                    }
                }
            }
        }
        for i in 0..<n { edge[i] = edge[i] == 2 ? 1 : 0 }

        // Moore 邻域追踪
        let nb = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
        var visited = [UInt8](repeating: 0, count: n)
        let minLen = max(3, Int(round(8 - detail * 5)))
        let eps = Float(0.28 + (1 - detail / 100.0) * 1.05)
        var result: [Contour] = []
        var chainCount = 0, rejected = 0

        for y in 1..<(h - 1) {
            let row = y * w
            for x in 1..<(w - 1) {
                let start = row + x
                if edge[start] == 0 || visited[start] == 1 { continue }
                var chain = [CGPoint(x: CGFloat(x), y: CGFloat(y))]
                var mags: [Float] = [nms[start]]
                visited[start] = 1
                var cx = x, cy = y, back = 4
                for _ in 0..<3000 {
                    var found = false
                    for k in 1...8 {
                        let d = (back + k) & 7
                        let nx = cx + nb[d].0, ny = cy + nb[d].1
                        if nx <= 0 || ny <= 0 || nx >= w - 1 || ny >= h - 1 { continue }
                        let ni = ny * w + nx
                        if edge[ni] == 1 && visited[ni] == 0 {
                            visited[ni] = 1
                            chain.append(CGPoint(x: CGFloat(nx), y: CGFloat(ny)))
                            mags.append(nms[ni])
                            cx = nx; cy = ny
                            back = (d + 4) & 7
                            found = true
                            break
                        }
                    }
                    if !found { break }
                }
                if chain.count >= minLen {
                    chainCount += 1
                    if !isScanlineArtifact(chain) {
                        let simplified = simplify(points: chain, mags: mags, eps: eps, maxMag: maxMag)
                        result.append(simplified)
                    } else { rejected += 1 }
                }
            }
        }
        if ProcessInfo.processInfo.environment["YIHAN_DEBUG"] != nil {
            let edgeCount = edge.reduce(0) { $0 + Int($1) }
            print("[dbg] edgeStrong=\(edgeCount) chains=\(chainCount) rejected=\(rejected) kept=\(result.count)")
        }
        return result
    }

    /// 剔除「整行/整列锯齿」伪轮廓（Canny 边缘过密时的典型伪影）
    private static func isScanlineArtifact(_ chain: [CGPoint]) -> Bool {
        if chain.count > 900 { return true }
        if chain.count < 24 { return false }
        var axisAligned = 0
        for i in 1..<chain.count {
            let dx = abs(chain[i].x - chain[i - 1].x)
            let dy = abs(chain[i].y - chain[i - 1].y)
            if (dx == 0 && dy > 0) || (dy == 0 && dx > 0) { axisAligned += 1 }
        }
        return Double(axisAligned) / Double(max(1, chain.count - 1)) > 0.82
    }

    private static func simplify(
        points: [CGPoint], mags: [Float], eps: Float, maxMag: Float
    ) -> Contour {
        let eps2 = eps * eps
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true
        var stack: [(Int, Int)] = [(0, points.count - 1)]
        while let (s, e) = stack.popLast() {
            let a = points[s], b = points[e]
            let dx = b.x - a.x, dy = b.y - a.y
            let len2 = CGFloat(dx * dx + dy * dy)
            var best: CGFloat = -1, idx = -1
            for i in (s + 1)..<e {
                let p = points[i]
                var t: CGFloat = len2 > 0 ? ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2 : 0
                t = max(0, min(1, t))
                let px = a.x + t * dx - p.x, py = a.y + t * dy - p.y
                let d2 = px * px + py * py
                if d2 > best { best = d2; idx = i }
            }
            if best > CGFloat(eps2) && idx > s && idx < e {
                keep[idx] = true
                stack.append((s, idx))
                stack.append((idx, e))
            }
        }
        var out: [CGPoint] = []
        var sum: Float = 0
        for i in 0..<points.count where keep[i] {
            out.append(points[i])
            sum += mags[i]
        }
        let sig = maxMag > 0 ? Double(sum / Float(max(1, out.count)) / maxMag) : 0
        return Contour(points: out, significance: sig)
    }
}
