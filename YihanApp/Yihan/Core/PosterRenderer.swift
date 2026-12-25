import CoreGraphics
import CoreText
import Foundation

/// 海报版面参数：只调纸面布局，不动已经落下的那一笔
public struct PosterLayout: Codable, Sendable {
    /// 天地留白 0..1
    public var margin: Double = 0.5
    /// 版心框线粗细 0..1
    public var frameWeight: Double = 0.5
    /// 题跋位置 0..1
    public var quoteOffset: Double = 0.5
    /// 是否落版号
    public var showEdition: Bool = true
    /// 是否落删减印痕：完整 → 取舍 → 落墨
    public var showLineage: Bool = true

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case margin, frameWeight, quoteOffset, showEdition, showLineage
    }

    /// 旧版作品索引没有线谱字段，缺省时按有处理
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        margin = try c.decodeIfPresent(Double.self, forKey: .margin) ?? 0.5
        frameWeight = try c.decodeIfPresent(Double.self, forKey: .frameWeight) ?? 0.5
        quoteOffset = try c.decodeIfPresent(Double.self, forKey: .quoteOffset) ?? 0.5
        showEdition = try c.decodeIfPresent(Bool.self, forKey: .showEdition) ?? true
        showLineage = try c.decodeIfPresent(Bool.self, forKey: .showLineage) ?? true
    }

    public var sideMarginRatio: CGFloat { 0.095 + CGFloat(margin) * 0.055 }
    public var topMarginRatio: CGFloat { 0.070 + CGFloat(margin) * 0.045 }
    public var bottomMarginRatio: CGFloat { 0.095 + CGFloat(margin) * 0.050 }
    public var framePointWidth: CGFloat { 0.6 + CGFloat(frameWeight) * 1.0 }
}

/// 整版海报渲染：A4 竖幅（210 × 297 mm）300 dpi，不闭合版心 + 一笔 + 题跋 + 版号
public enum PosterRenderer {
    public static let width: CGFloat = 2480
    public static let height: CGFloat = 3508
    public static let dpi: CGFloat = 300

    struct Composition {
        let frame: CGRect
        let artRect: CGRect
        let crop: CGRect
        let quoteBaseline: CGFloat
        let quoteFontPx: CGFloat
        let editionPosition: CGPoint
        let colophonPosition: CGPoint
        let frameLinePx: CGFloat
    }

    /// 取景框：整幅落版，保留发际、轮廓与肩线的完整一笔（左上原点）
    static func posterCrop(result: PipelineResult, inkSize: CGSize) -> CGRect {
        CGRect(x: 0, y: 0, width: inkSize.width, height: inkSize.height)
    }

    static func composition(
        for layout: PosterLayout,
        crop: CGRect,
        quoteLength: Int
    ) -> Composition {
        let side = layout.sideMarginRatio * width
        let top = layout.topMarginRatio * height
        let bottom = layout.bottomMarginRatio * height
        let frame = CGRect(x: side, y: bottom, width: width - side * 2, height: height - top - bottom)

        let inner = frame.insetBy(dx: frame.width * 0.045, dy: frame.height * 0.035)
        let ratio = crop.width / max(1, crop.height)
        let scale = min(inner.width / ratio, inner.height)
        let drawW = ratio * scale
        let drawH = scale
        let artRect = CGRect(
            x: inner.midX - drawW / 2,
            y: inner.midY - drawH / 2,
            width: drawW,
            height: drawH
        )

        // 题跋落在版心下方右侧；长句自动收敛字号，保证不越纸边
        let quoteFontPx: CGFloat = quoteLength <= 14 ? 60 : (quoteLength <= 22 ? 46 : 36)
        let quoteBaseline = frame.minY - height * (0.032 + CGFloat(layout.quoteOffset) * 0.012)
        let editionPosition = CGPoint(x: width - side, y: height * 0.042)
        let colophonPosition = CGPoint(x: frame.minX + 30, y: frame.minY + 40)
        let frameLinePx = (0.5 + CGFloat(layout.frameWeight) * 0.7) * dpi / 72.0
        return Composition(
            frame: frame,
            artRect: artRect,
            crop: crop,
            quoteBaseline: quoteBaseline,
            quoteFontPx: quoteFontPx,
            editionPosition: editionPosition,
            colophonPosition: colophonPosition,
            frameLinePx: frameLinePx
        )
    }

    /// 落墨这一阶的线数：单线算法恒为一笔
    static func finalStrokeCount(_ result: PipelineResult) -> Int {
        switch result.algorithm {
        case .singleLine:
            return result.singlePath.isEmpty ? result.segments.count : 1
        case .hatching:
            return result.hatchLines.count
        default:
            return result.segments.count
        }
    }

    /// 生成整版海报位图
    public static func renderImage(
        result: PipelineResult,
        params: ProcessingParams,
        quote: String?,
        edition: Int,
        layout: PosterLayout,
        outputScale: CGFloat = 1
    ) -> CGImage {
        let ink = Renderer.renderArtwork(result: result, params: params, showFrame: false)
        let inkSize = CGSize(width: ink.width, height: ink.height)
        let crop = posterCrop(result: result, inkSize: inkSize)
        let c = composition(for: layout, crop: crop, quoteLength: quote?.count ?? 0)

        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil, width: Int((width * outputScale).rounded()),
            height: Int((height * outputScale).rounded()),
            bitsPerComponent: 8, bytesPerRow: 0, space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.scaleBy(x: outputScale, y: outputScale)
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // 不闭合版心：左右竖线 + 下横线 + 上边两端角标
        strokeOpenFrame(c.frame, lineWidth: c.frameLinePx, in: ctx)

        // 线稿：按取景框裁切落入版心，CG 左下原点与 ink 同向
        let cropCG = CGRect(
            x: crop.minX,
            y: inkSize.height - crop.maxY,
            width: crop.width,
            height: crop.height
        )
        let sx = c.artRect.width / cropCG.width
        let sy = c.artRect.height / cropCG.height
        ctx.saveGState()
        ctx.clip(to: c.artRect)
        ctx.translateBy(x: c.artRect.minX - cropCG.minX * sx, y: c.artRect.minY - cropCG.minY * sy)
        ctx.scaleBy(x: sx, y: sy)
        ctx.draw(ink, in: CGRect(x: 0, y: 0, width: inkSize.width, height: inkSize.height))
        ctx.restoreGState()

        // 三阶数字印痕：把删减留在纸角，不占画面
        if layout.showLineage {
            let text = "\(result.fullContours.count) → \(result.reducedContours.count) → \(finalStrokeCount(result))"
            drawText(
                text,
                in: ctx,
                fontSize: 20,
                kern: 2,
                baseline: c.colophonPosition.y,
                centerX: nil,
                rightX: nil,
                leftX: c.colophonPosition.x,
                gray: 0.58
            )
        }

        // 题跋：右下落定，与版号呼应
        if let quote, !quote.isEmpty {
            drawText(
                quote,
                in: ctx,
                fontSize: c.quoteFontPx,
                kern: 5,
                baseline: c.quoteBaseline,
                centerX: nil,
                rightX: c.frame.maxX,
                gray: 0.28
            )
        }

        // 版号
        if layout.showEdition {
            drawText(
                "1 / \(edition)",
                in: ctx,
                fontSize: 26,
                kern: 3,
                baseline: c.editionPosition.y,
                centerX: nil,
                rightX: c.editionPosition.x,
                gray: 0.46
            )
        }
        return ctx.makeImage()!
    }

    /// 生成整版海报 SVG（真矢量：线稿路径 + 框 + 题跋 + 版号）
    public static func buildSVG(
        result: PipelineResult,
        params: ProcessingParams,
        quote: String?,
        edition: Int,
        layout: PosterLayout
    ) -> String {
        let crop = posterCrop(result: result, inkSize: result.imageSize)
        let c = composition(for: layout, crop: crop, quoteLength: quote?.count ?? 0)
        let s = c.artRect.width / crop.width
        let ox = c.artRect.minX - crop.minX * s
        let oy = height - c.artRect.maxY - crop.minY * s

        let cap: CGFloat = c.frame.width * 0.13
        let svgTop = height - c.frame.maxY
        let svgBottom = height - c.frame.minY
        let quoteY = height - c.quoteBaseline
        let editionY = height - c.editionPosition.y
        let colophonY = height - c.colophonPosition.y

        var out: [String] = [
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(Int(width))\" height=\"\(Int(height))\" viewBox=\"0 0 \(Int(width)) \(Int(height))\">",
            "<rect width=\"\(Int(width))\" height=\"\(Int(height))\" fill=\"#ffffff\"/>",
            "<g fill=\"none\" stroke=\"#000000\" stroke-width=\"\(fmt(c.frameLinePx))\" stroke-linecap=\"square\">",
            "<path d=\"M\(fmt(c.frame.minX)) \(fmt(svgTop)) L\(fmt(c.frame.minX)) \(fmt(svgBottom)) L\(fmt(c.frame.maxX)) \(fmt(svgBottom)) L\(fmt(c.frame.maxX)) \(fmt(svgTop))\"/>",
            "<path d=\"M\(fmt(c.frame.minX)) \(fmt(svgTop)) L\(fmt(c.frame.minX + cap)) \(fmt(svgTop))\"/>",
            "<path d=\"M\(fmt(c.frame.maxX - cap)) \(fmt(svgTop)) L\(fmt(c.frame.maxX)) \(fmt(svgTop))\"/>",
            "</g>",
            "<g transform=\"translate(\(fmt(ox)) \(fmt(oy))) scale(\(fmt(s)))\" fill=\"#000000\">"
        ]
        for seg in result.segments where seg.points.count >= 2 {
            let pts = Renderer.ribbon(points: seg.points, widths: seg.widths)
            let d = "M" + pts.map { "\(fmt($0.x)) \(fmt($0.y))" }.joined(separator: "L") + "Z"
            out.append("<path d=\"\(d)\" fill-opacity=\"\(String(format: "%.2f", seg.opacity))\"/>")
        }
        if result.algorithm == .topology {
            for lm in result.face?.landmarks ?? [] {
                out.append("<circle cx=\"\(fmt(lm.point.x))\" cy=\"\(fmt(lm.point.y))\" r=\"1.4\"/>")
            }
        }
        if !result.hatchLines.isEmpty {
            out.append("</g><g transform=\"translate(\(fmt(ox)) \(fmt(oy))) scale(\(fmt(s)))\" stroke=\"#000000\" stroke-width=\"0.6\" stroke-linecap=\"round\">")
            for (a, b, alpha) in result.hatchLines {
                out.append("<line x1=\"\(fmt(a.x))\" y1=\"\(fmt(a.y))\" x2=\"\(fmt(b.x))\" y2=\"\(fmt(b.y))\" stroke-opacity=\"\(String(format: "%.2f", alpha))\"/>")
            }
        }
        out.append("</g>")

        if layout.showLineage {
            let text = "\(result.fullContours.count) → \(result.reducedContours.count) → \(finalStrokeCount(result))"
            out.append("<text x=\"\(fmt(c.colophonPosition.x))\" y=\"\(fmt(colophonY))\" text-anchor=\"start\" font-family=\"Songti SC, STSong, serif\" font-size=\"20\" letter-spacing=\"2\" fill=\"#949494\">\(escape(text))</text>")
        }
        if let quote, !quote.isEmpty {
            out.append("<text x=\"\(fmt(c.frame.maxX))\" y=\"\(fmt(quoteY))\" text-anchor=\"end\" font-family=\"Songti SC, STSong, serif\" font-size=\"\(Int(c.quoteFontPx))\" letter-spacing=\"5\" fill=\"#474747\">\(escape(quote))</text>")
        }
        if layout.showEdition {
            out.append("<text x=\"\(fmt(c.editionPosition.x))\" y=\"\(fmt(editionY))\" text-anchor=\"end\" font-family=\"Songti SC, STSong, serif\" font-size=\"26\" letter-spacing=\"3\" fill=\"#757575\">1 / \(edition)</text>")
        }
        out.append("</svg>")
        return out.joined(separator: "\n")
    }

    private static func strokeOpenFrame(
        _ frame: CGRect, lineWidth: CGFloat, in ctx: CGContext
    ) {
        let cap = frame.width * 0.13
        let h = lineWidth / 2
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.butt)
        ctx.move(to: CGPoint(x: frame.minX + h, y: frame.maxY - h))
        ctx.addLine(to: CGPoint(x: frame.minX + h, y: frame.minY + h))
        ctx.addLine(to: CGPoint(x: frame.maxX - h, y: frame.minY + h))
        ctx.addLine(to: CGPoint(x: frame.maxX - h, y: frame.maxY - h))
        ctx.strokePath()
        ctx.beginPath()
        ctx.move(to: CGPoint(x: frame.minX + h, y: frame.maxY - h))
        ctx.addLine(to: CGPoint(x: frame.minX + cap, y: frame.maxY - h))
        ctx.move(to: CGPoint(x: frame.maxX - cap, y: frame.maxY - h))
        ctx.addLine(to: CGPoint(x: frame.maxX - h, y: frame.maxY - h))
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - 文字绘制

    private static func drawText(
        _ text: String,
        in ctx: CGContext,
        fontSize: CGFloat,
        kern: CGFloat,
        baseline: CGFloat,
        centerX: CGFloat? = nil,
        rightX: CGFloat? = nil,
        leftX: CGFloat? = nil,
        gray: CGFloat
    ) {
        let font = CTFontCreateWithName("Songti SC" as CFString, fontSize, nil)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTKernAttributeName: kern,
            kCTForegroundColorAttributeName: CGColor(red: gray, green: gray, blue: gray, alpha: 1)
        ]
        let attr = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attrs as CFDictionary)!
        let line = CTLineCreateWithAttributedString(attr)
        let lineWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
        let x: CGFloat
        if let centerX {
            x = centerX - lineWidth / 2
        } else if let rightX {
            x = rightX - lineWidth
        } else if let leftX {
            x = leftX
        } else {
            x = 0
        }
        ctx.textPosition = CGPoint(x: x, y: baseline)
        CTLineDraw(line, ctx)
    }

    private static func fmt(_ v: CGFloat) -> String {
        String(format: "%.1f", v)
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
