import CoreGraphics
import CoreText
import Foundation

/// 黑白装裱渲染：变宽笔迹、排线、三角网、SVG 矢量与验证图拼版
public enum Renderer {

    // MARK: - 主作品渲染

    public static func renderArtwork(
        result: PipelineResult,
        params: ProcessingParams = ProcessingParams(),
        canvasSize: CGSize? = nil,
        showFrame: Bool? = nil
    ) -> CGImage {
        let framed = showFrame ?? params.framed
        let outerPad: CGFloat = framed ? 34 : 0
        let frameStroke: CGFloat = framed ? 1.5 : 0
        let w = canvasSize?.width ?? (result.imageSize.width + outerPad * 2 + frameStroke * 2)
        let h = canvasSize?.height ?? (result.imageSize.height + outerPad * 2 + frameStroke * 2)
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil, width: Int(w.rounded()), height: Int(h.rounded()),
            bitsPerComponent: 8, bytesPerRow: 0, space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        // 纯白纸面
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        // 1px 黑框
        if framed {
            ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            ctx.setLineWidth(frameStroke)
            ctx.stroke(CGRect(x: 0.75, y: 0.75, width: w - 1.5, height: h - 1.5))
        }

        // 画框内再留白
        let boxPad = framed ? outerPad + 14 + min(w, h) * params.innerPadding * 0.35 : 16
        let availW = w - boxPad * 2
        let availH = h - boxPad * 2
        let scale = min(availW / result.imageSize.width, availH / result.imageSize.height)
        let drawW = result.imageSize.width * scale
        let drawH = result.imageSize.height * scale
        let ox = (w - drawW) / 2
        let oy = (h - drawH) / 2
        let T: (CGPoint) -> CGPoint = { p in
            CGPoint(x: ox + p.x * scale, y: h - (oy + p.y * scale))
        }

        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 几何切面：按灰度填充三角面
        if result.algorithm == .facets {
            for tri in result.triangles where tri.count == 3 {
                let c = centroid(tri)
                let ix = max(0, min(result.grayWidth - 1, Int(c.x)))
                let iy = max(0, min(result.grayHeight - 1, Int(c.y)))
                let lum = Double(result.grayscale[iy * result.grayWidth + ix]) / 255.0
                let shade = max(0, min(0.72, (0.95 - lum) * 0.95))
                if shade < 0.04 { continue }
                ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: shade))
                ctx.beginPath()
                ctx.move(to: T(tri[0]))
                ctx.addLine(to: T(tri[1]))
                ctx.addLine(to: T(tri[2]))
                ctx.closePath()
                ctx.fillPath()
                ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.42))
                ctx.setLineWidth(0.6)
                ctx.strokePath()
            }
        }

        // 排线
        for (a, b, alpha) in result.hatchLines {
            ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: alpha))
            ctx.setLineWidth(max(0.35, params.lineWidth * 0.5))
            ctx.move(to: T(a))
            ctx.addLine(to: T(b))
            ctx.strokePath()
        }

        // 主笔画（变宽墨迹）
        for seg in result.segments where seg.points.count >= 2 {
            let pts = seg.points.map(T)
            let widthScale = max(0.9, min(2.0, scale * 2.8))
            let widths = seg.widths.map { $0 * widthScale }
            let polygon = ribbon(points: pts, widths: widths)
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: seg.opacity))
            ctx.beginPath()
            ctx.move(to: polygon[0])
            for i in 1..<polygon.count { ctx.addLine(to: polygon[i]) }
            ctx.closePath()
            ctx.fillPath()

            // 枯笔飞白：仅在高墨量段叠两道极细留白
            if params.dryBrush && result.algorithm == .singleLine {
                ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.72))
                ctx.setLineWidth(max(0.4, params.lineWidth * scale * 0.24))
                for offset in [CGFloat(-0.12), CGFloat(0.16)] {
                    var drawing = false
                    for i in 0..<pts.count {
                        let heavy = widths[i] > params.lineWidth * scale * 1.55
                        if heavy {
                            let n = normal(at: i, in: pts)
                            let q = CGPoint(x: pts[i].x + n.x * widths[i] * offset,
                                            y: pts[i].y + n.y * widths[i] * offset)
                            if !drawing { ctx.move(to: q); drawing = true }
                            else { ctx.addLine(to: q) }
                        } else if drawing {
                            ctx.strokePath()
                            drawing = false
                        }
                    }
                    if drawing { ctx.strokePath() }
                }
            }
        }

        // 点线拓扑：线段端点与关键点
        if result.algorithm == .topology {
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            for lm in result.face?.landmarks ?? [] {
                let c = T(lm.point)
                ctx.fillEllipse(in: CGRect(x: c.x - 1.4, y: c.y - 1.4, width: 2.8, height: 2.8))
            }
        }
        ctx.restoreGState()
        return ctx.makeImage()!
    }

    private static func ribbon(points: [CGPoint], widths: [CGFloat]) -> [CGPoint] {
        let n = points.count
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0..<n {
            let normal = normal(at: i, in: points)
            let hw = max(0.15, widths[i] / 2)
            left.append(CGPoint(x: points[i].x + normal.x * hw, y: points[i].y + normal.y * hw))
            right.append(CGPoint(x: points[i].x - normal.x * hw, y: points[i].y - normal.y * hw))
        }
        return left + right.reversed()
    }

    private static func normal(at i: Int, in pts: [CGPoint]) -> CGPoint {
        let n = pts.count
        let a = pts[max(0, i - 1)], b = pts[min(n - 1, i + 1)]
        let dx = b.x - a.x, dy = b.y - a.y
        let len = hypot(dx, dy)
        if len < 1e-4 { return CGPoint(x: 0, y: 1) }
        return CGPoint(x: -dy / len, y: dx / len)
    }

    private static func centroid(_ pts: [CGPoint]) -> CGPoint {
        let sx = pts.reduce(0) { $0 + $1.x }
        let sy = pts.reduce(0) { $0 + $1.y }
        return CGPoint(x: sx / CGFloat(pts.count), y: sy / CGFloat(pts.count))
    }

    public static func renderContourSheet(
        contours: [Contour],
        sourceSize: CGSize,
        canvasSize: CGSize,
        framed: Bool = false,
        lineWidth: CGFloat = 0.75
    ) -> CGImage {
        let dummy = PipelineResult(
            imageSize: sourceSize,
            face: nil, fullContours: contours, reducedContours: contours,
            singlePath: [], bridgeRanges: [],
            segments: contours.map { c in
                InkSegment(
                    points: c.points,
                    widths: [CGFloat](repeating: lineWidth, count: c.points.count),
                    opacity: 0.9, isBridge: false
                )
            },
            triangles: [], hatchLines: [],
            grayscale: [], grayWidth: 0, grayHeight: 0,
            algorithm: .singleLine, timing: [:]
        )
        return renderArtwork(result: dummy, params: ProcessingParams(), canvasSize: canvasSize, showFrame: framed)
    }

    // MARK: - 关键点对齐图

    public static func renderLandmarkOverlay(image: CGImage, face: FaceInfo?) -> CGImage {
        let w = image.width, h = image.height
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let face = face else { return ctx.makeImage()! }
        let s = CGFloat(w) / face.boundingBox.width // 仅用于标注尺寸，实际点已是原图坐标
        _ = s

        let box = CGRect(
            x: face.boundingBox.origin.x,
            y: CGFloat(h) - face.boundingBox.origin.y - face.boundingBox.height,
            width: face.boundingBox.width,
            height: face.boundingBox.height
        )
        ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.55))
        ctx.setLineWidth(1.5)
        ctx.stroke(box)

        for lm in face.landmarks {
            let p = CGPoint(x: lm.point.x, y: CGFloat(h) - lm.point.y)
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.95))
            ctx.fillEllipse(in: CGRect(x: p.x - 1.6, y: p.y - 1.6, width: 3.2, height: 3.2))
            ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
            ctx.setLineWidth(0.8)
            ctx.strokeEllipse(in: CGRect(x: p.x - 1.6, y: p.y - 1.6, width: 3.2, height: 3.2))
        }
        return ctx.makeImage()!
    }

    // MARK: - SVG 矢量导出

    public static func buildSVG(result: PipelineResult, params: ProcessingParams = ProcessingParams()) -> String {
        let w = result.imageSize.width, h = result.imageSize.height
        var out = [
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(Int(w))\" height=\"\(Int(h))\" viewBox=\"0 0 \(Int(w)) \(Int(h))\">",
            "<rect width=\"\(Int(w))\" height=\"\(Int(h))\" fill=\"#ffffff\"/>",
            "<g fill=\"#000000\">"
        ]
        for seg in result.segments where seg.points.count >= 2 {
            let pts = ribbon(points: seg.points, widths: seg.widths)
            let d = "M" + pts.map { "\($0.x.rounded(1)) \($0.y.rounded(1))" }.joined(separator: "L") + "Z"
            out.append("<path d=\"\(d)\" fill-opacity=\"\(String(format: "%.2f", seg.opacity))\"/>")
        }
        out.append("</g>")
        if !result.hatchLines.isEmpty {
            out.append("<g stroke=\"#000000\" stroke-width=\"0.6\" stroke-linecap=\"round\">")
            for (a, b, alpha) in result.hatchLines {
                out.append("<line x1=\"\(a.x.rounded(1))\" y1=\"\(a.y.rounded(1))\" x2=\"\(b.x.rounded(1))\" y2=\"\(b.y.rounded(1))\" stroke-opacity=\"\(String(format: "%.2f", alpha))\"/>")
            }
            out.append("</g>")
        }
        out.append("</svg>")
        return out.joined(separator: "\n")
    }

    // MARK: - 验证拼版

    public static func composeRow(images: [CGImage], labels: [String], gap: CGFloat = 24) -> CGImage {
        let h = images.map { CGFloat($0.height) }.max() ?? 100
        let totalW = images.reduce(CGFloat(0)) { $0 + CGFloat($1.width) } + gap * CGFloat(images.count + 1)
        let labelH: CGFloat = 36
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil, width: Int(totalW.rounded()), height: Int((h + labelH).rounded()),
            bitsPerComponent: 8, bytesPerRow: 0, space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(CGColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: totalW, height: h + labelH))
        var x = gap
        for (i, img) in images.enumerated() {
            ctx.draw(img, in: CGRect(x: x, y: labelH, width: CGFloat(img.width), height: CGFloat(img.height)))
            if i < labels.count {
                let font = CTFontCreateWithName("Songti SC" as CFString, 15, nil)
                let attrs: [CFString: Any] = [
                    kCTFontAttributeName: font,
                    kCTForegroundColorAttributeName: CGColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1)
                ]
                let str = CFAttributedStringCreate(kCFAllocatorDefault, labels[i] as CFString, attrs as CFDictionary)!
                let line = CTLineCreateWithAttributedString(str)
                ctx.textPosition = CGPoint(x: x, y: 12)
                CTLineDraw(line, ctx)
            }
            x += CGFloat(img.width) + gap
        }
        return ctx.makeImage()!
    }
}

private extension CGFloat {
    func rounded(_ digits: Int) -> String {
        String(format: "%.\(digits)f", self)
    }
}
