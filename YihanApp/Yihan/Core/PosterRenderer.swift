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
        /// 第二行（末行）基线
        let quoteBaseline: CGFloat
        let quoteFontPx: CGFloat
        let quoteLineHeight: CGFloat
        let quoteLines: [String]
        let colophonPosition: CGPoint
    }

    private static let quoteFontName = "PingFangSC-Semibold"
    private static let smallFontName = "PingFangSC-Light"
    private static let editionPx: CGFloat = 28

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

    /// 把题跋断成两行：优先在标点处断开，并让两行字数尽量均衡
    static func quoteLines(from raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let explicit = trimmed.split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if explicit.count >= 2 { return Array(explicit.prefix(2)) }

        let chars = Array(trimmed)
        guard chars.count >= 6 else { return [trimmed] }
        let endPunct: Set<Character> = ["，", "。", "；", "：", "、", "！", "？", "—", "」", "』", "”", "）", ",", ".", ";", ":", "!", "?"]
        let noStart: Set<Character> = ["，", "。", "；", "：", "、", "！", "？", "」", "』", "”", "）", ",", ".", ";", ":", "!", "?"]
        let noEnd: Set<Character> = ["「", "『", "“", "（", "("]
        let lo = min(4, chars.count - 3)
        let hi = max(lo, chars.count - 3)
        var best = chars.count / 2
        var bestScore = -Double.greatestFiniteMagnitude
        for i in lo...hi {
            let balance = -abs(Double(i) - Double(chars.count - i)) / Double(chars.count)
            var score = balance * 4
            if endPunct.contains(chars[i - 1]) { score += 3 }
            if noStart.contains(chars[i]) { score -= 6 }
            if noEnd.contains(chars[i - 1]) { score -= 6 }
            if score > bestScore { bestScore = score; best = i }
        }
        return [String(chars[..<best]), String(chars[best...])]
    }

    static func composition(
        for layout: PosterLayout,
        crop: CGRect,
        quote: String?,
        editionWidth: CGFloat = 0,
        maxQuoteWidth: CGFloat = width - 2 * sideMargin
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

        // 藏品标签式底边：印痕居左，题跋双行加粗居右，末行与印痕齐底
        let baseline = height * (0.085 + max(0, min(1, CGFloat(layout.quoteOffset))) * 0.04)
        let lines = quoteLines(from: quote ?? "")
        let longest = lines.map(\.count).max() ?? 0
        var quoteFontPx: CGFloat = longest <= 10 ? 72 : (longest <= 14 ? 64 : (longest <= 18 ? 56 : 48))
        let kern: CGFloat = 2
        while quoteFontPx > 32 {
            let fits = lines.enumerated().allSatisfy { idx, line in
                let allowed = maxQuoteWidth - (idx == lines.count - 1 ? editionWidth + 14 : 0)
                return measureText(line, fontSize: quoteFontPx, kern: kern, fontName: quoteFontName) <= allowed
            }
            if fits { break }
            quoteFontPx -= 4
        }
        return Composition(
            artRect: artRect,
            crop: crop,
            quoteBaseline: baseline,
            quoteFontPx: quoteFontPx,
            quoteLineHeight: quoteFontPx * 1.42,
            quoteLines: lines,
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
        let lineageText = "\(result.fullContours.count) → \(result.reducedContours.count) → \(finalStrokeCount(result))"
        let lineageWidth = layout.showLineage
            ? measureText(lineageText, fontSize: 20, kern: 1, fontName: smallFontName) : 0
        let editionText = layout.showEdition ? "· 1/\(edition)" : ""
        let editionWidth = editionText.isEmpty
            ? 0 : measureText(editionText, fontSize: editionPx, kern: 1, fontName: smallFontName)
        let maxQuoteWidth = width - sideMargin - (sideMargin + lineageWidth + 90)
        let c = composition(
            for: layout, crop: crop, quote: quote,
            editionWidth: editionWidth, maxQuoteWidth: maxQuoteWidth
        )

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

        // 三阶数字印痕：左下，与题跋末行齐底
        if layout.showLineage {
            drawText(
                lineageText,
                in: ctx,
                fontSize: 20,
                kern: 1,
                baseline: c.colophonPosition.y,
                leftX: c.colophonPosition.x,
                gray: 0.50,
                fontName: smallFontName
            )
        }

        // 题跋：右下两行，加粗放大；版号以小字缀于末行右端
        let rightEdge = width - sideMargin
        for (idx, line) in c.quoteLines.enumerated() {
            let isLast = idx == c.quoteLines.count - 1
            let baseline = c.quoteBaseline + CGFloat(c.quoteLines.count - 1 - idx) * c.quoteLineHeight
            let lineRight = isLast ? rightEdge - editionWidth - 14 : rightEdge
            drawText(
                line,
                in: ctx,
                fontSize: c.quoteFontPx,
                kern: 2,
                baseline: baseline,
                rightX: lineRight,
                gray: 0.24,
                fontName: quoteFontName
            )
        }
        if !editionText.isEmpty {
            drawText(
                editionText,
                in: ctx,
                fontSize: editionPx,
                kern: 1,
                baseline: c.quoteBaseline,
                rightX: rightEdge,
                gray: 0.48,
                fontName: smallFontName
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
        let lineageText = "\(result.fullContours.count) → \(result.reducedContours.count) → \(finalStrokeCount(result))"
        let lineageWidth = layout.showLineage
            ? measureText(lineageText, fontSize: 20, kern: 1, fontName: smallFontName) : 0
        let editionText = layout.showEdition ? "· 1/\(edition)" : ""
        let editionWidth = editionText.isEmpty
            ? 0 : measureText(editionText, fontSize: editionPx, kern: 1, fontName: smallFontName)
        let maxQuoteWidth = width - sideMargin - (sideMargin + lineageWidth + 90)
        let c = composition(
            for: layout, crop: crop, quote: quote,
            editionWidth: editionWidth, maxQuoteWidth: maxQuoteWidth
        )
        let s = c.artRect.width / crop.width
        let ox = c.artRect.minX - crop.minX * s
        let oy = height - c.artRect.maxY - crop.minY * s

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
            out.append("<text x=\"\(fmt(c.colophonPosition.x))\" y=\"\(fmt(colophonY))\" text-anchor=\"start\" font-family=\"PingFang SC, PingFangSC-Light, sans-serif\" font-weight=\"300\" font-size=\"20\" letter-spacing=\"1\" fill=\"#808080\">\(escape(lineageText))</text>")
        }
        if !c.quoteLines.isEmpty {
            let rightEdge = width - sideMargin
            let bottomY = height - c.quoteBaseline
            var spans: [String] = []
            for (idx, line) in c.quoteLines.enumerated() {
                let isLast = idx == c.quoteLines.count - 1
                let y = bottomY - CGFloat(c.quoteLines.count - 1 - idx) * c.quoteLineHeight
                let x = isLast ? rightEdge - editionWidth - 14 : rightEdge
                spans.append("<tspan x=\"\(fmt(x))\" y=\"\(fmt(y))\">\(escape(line))</tspan>")
            }
            if !editionText.isEmpty {
                spans.append("<tspan x=\"\(fmt(rightEdge))\" y=\"\(fmt(bottomY))\" font-family=\"PingFang SC, PingFangSC-Light, sans-serif\" font-weight=\"300\" font-size=\"\(Int(editionPx))\" letter-spacing=\"1\" fill=\"#7A7A7A\">\(escape(editionText))</tspan>")
            }
            out.append("<text text-anchor=\"end\" font-family=\"PingFang SC, PingFangSC-Semibold, sans-serif\" font-weight=\"600\" font-size=\"\(Int(c.quoteFontPx))\" letter-spacing=\"2\" fill=\"#3D3D3D\">\(spans.joined())</text>")
        }
        out.append("</svg>")
        return out.joined(separator: "\n")
    }

    // MARK: - 文字绘制

    private static func measureText(
        _ text: String,
        fontSize: CGFloat,
        kern: CGFloat,
        fontName: String
    ) -> CGFloat {
        let font = CTFontCreateWithName(fontName as CFString, fontSize, nil)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTKernAttributeName: kern
        ]
        let attr = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attrs as CFDictionary)!
        let line = CTLineCreateWithAttributedString(attr)
        return CTLineGetTypographicBounds(line, nil, nil, nil)
    }

    @discardableResult
    private static func drawText(
        _ text: String,
        in ctx: CGContext,
        fontSize: CGFloat,
        kern: CGFloat,
        baseline: CGFloat,
        centerX: CGFloat? = nil,
        rightX: CGFloat? = nil,
        leftX: CGFloat? = nil,
        gray: CGFloat,
        fontName: String = "PingFangSC-Light"
    ) -> CGFloat {
        let font = CTFontCreateWithName(fontName as CFString, fontSize, nil)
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
        return lineWidth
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
