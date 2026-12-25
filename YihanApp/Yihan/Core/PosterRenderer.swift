import CoreGraphics
import CoreText
import Foundation

/// 海报版面参数：只调纸面布局，不动已经落下的那一笔
public struct PosterLayout: Codable, Sendable {
    /// 一笔大小 0..1（越大主体越饱满）
    public var margin: Double = 0.5
    /// 兼容旧索引的框线粗细字段；新版无框版面不再使用
    public var frameWeight: Double = 0.5
    /// 落款高低 0..1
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
}

/// 整版海报渲染：A4 竖幅（210 × 297 mm）300 dpi，无框近景入画 + 底边一行落款
public enum PosterRenderer {
    public static let width: CGFloat = 2480
    public static let height: CGFloat = 3508
    public static let dpi: CGFloat = 300

    private static let sideMargin: CGFloat = width * 0.105

    struct Composition {
        let artRect: CGRect
        let crop: CGRect
        let quoteBaseline: CGFloat
        let quoteFontPx: CGFloat
        let editionBaseline: CGFloat
        let colophonPosition: CGPoint
    }

    /// 取景框：单线按真实墨迹外接框收紧，让这一笔真正立住；其余算法满幅铺展
    static func posterCrop(result: PipelineResult, inkSize: CGSize) -> CGRect {
        let full = CGRect(x: 0, y: 0, width: inkSize.width, height: inkSize.height)
        guard result.algorithm == .singleLine, !result.singlePath.isEmpty,
              inkSize.width > 0, inkSize.height > 0 else { return full }
        var minX = result.singlePath[0].x, maxX = minX
        var minY = result.singlePath[0].y, maxY = minY
        for p in result.singlePath {
            if p.x < minX { minX = p.x }
            if p.x > maxX { maxX = p.x }
            if p.y < minY { minY = p.y }
            if p.y > maxY { maxY = p.y }
        }
        var box = CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
        box = box.insetBy(dx: -box.width * 0.06, dy: -box.height * 0.06)
        return box.intersection(full)
    }

    static func composition(
        for layout: PosterLayout,
        crop: CGRect,
        quoteLength: Int
    ) -> Composition {
        // 主体按纸宽 66%–86% 自适应；默认 0.5 → 76%，重心略偏上
        let targetW = width * (0.66 + max(0, min(1, CGFloat(layout.margin))) * 0.20)
        let ratio = crop.width / max(1, crop.height)
        let maxH = height * 0.72
        var drawH = min(targetW / ratio, maxH)
        var drawW = drawH * ratio
        if drawW > targetW {
            drawW = targetW
            drawH = drawW / ratio
        }
        let artRect = CGRect(
            x: (width - drawW) / 2,
            y: height * 0.60 - drawH / 2,
            width: drawW,
            height: drawH
        )

        // 印痕、题跋与版号收在同一条底边关系里
        let baseline = height * (0.085 + max(0, min(1, CGFloat(layout.quoteOffset))) * 0.04)
        let quoteFontPx: CGFloat = quoteLength <= 14 ? 46 : (quoteLength <= 22 ? 40 : 32)
        return Composition(
            artRect: artRect,
            crop: crop,
            quoteBaseline: baseline,
            quoteFontPx: quoteFontPx,
            editionBaseline: baseline - 44,
            colophonPosition: CGPoint(x: sideMargin, y: baseline)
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

        // 三阶数字印痕：左下，与题跋同基线
        if layout.showLineage {
            let text = "\(result.fullContours.count) → \(result.reducedContours.count) → \(finalStrokeCount(result))"
            drawText(
                text,
                in: ctx,
                fontSize: 20,
                kern: 2,
                baseline: c.colophonPosition.y,
                leftX: c.colophonPosition.x,
                gray: 0.58
            )
        }

        // 题跋：右下落定，与印痕呼应
        if let quote, !quote.isEmpty {
            drawText(
                quote,
                in: ctx,
                fontSize: c.quoteFontPx,
                kern: 5,
                baseline: c.quoteBaseline,
                rightX: width - sideMargin,
                gray: 0.30
            )
        }

        // 版号：题跋下方，同一右缘
        if layout.showEdition {
            drawText(
                "1 / \(edition)",
                in: ctx,
                fontSize: 20,
                kern: 2,
                baseline: c.editionBaseline,
                rightX: width - sideMargin,
                gray: 0.62
            )
        }
        return ctx.makeImage()!
    }

    /// 生成整版海报 SVG（真矢量：线稿路径 + 题跋 + 印痕 + 版号）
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

        let quoteY = height - c.quoteBaseline
        let editionY = height - c.editionBaseline
        let colophonY = height - c.colophonPosition.y

        var out: [String] = [
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(Int(width))\" height=\"\(Int(height))\" viewBox=\"0 0 \(Int(width)) \(Int(height))\">",
            "<rect width=\"\(Int(width))\" height=\"\(Int(height))\" fill=\"#ffffff\"/>",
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
            out.append("<text x=\"\(fmt(width - sideMargin))\" y=\"\(fmt(quoteY))\" text-anchor=\"end\" font-family=\"Songti SC, STSong, serif\" font-size=\"\(Int(c.quoteFontPx))\" letter-spacing=\"5\" fill=\"#4D4D4D\">\(escape(quote))</text>")
        }
        if layout.showEdition {
            out.append("<text x=\"\(fmt(width - sideMargin))\" y=\"\(fmt(editionY))\" text-anchor=\"end\" font-family=\"Songti SC, STSong, serif\" font-size=\"20\" letter-spacing=\"2\" fill=\"#9E9E9E\">1 / \(edition)</text>")
        }
        out.append("</svg>")
        return out.joined(separator: "\n")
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
