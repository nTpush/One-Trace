import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import YihanCore

func loadImage(_ url: URL) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}

func savePNG(_ image: CGImage, to url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        print("无法写入 \(url.lastPathComponent)")
        return
    }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

@main
struct YihanVerifyCLI {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count >= 2 else {
            print("用法: yihan-verify <照片路径> [输出目录]")
            exit(1)
        }
        let inputURL = URL(fileURLWithPath: args[1])
        let outputDir = URL(fileURLWithPath: args.count >= 3 ? args[2] : (NSHomeDirectory() + "/Desktop/yihan-verify"))
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        guard let image = loadImage(inputURL) else {
            print("无法读取图片: \(inputURL.path)")
            exit(1)
        }
        print("输入: \(image.width) x \(image.height)")

        let params = ProcessingParams()

        // 1. 关键点检测
        let face = try await LandmarkDetector.detect(in: image)
        print("关键点: \(face?.pointCount ?? 0) 点, revision \(face?.revision ?? -1)")
        if let f = face {
            print("姿态: roll=\(f.roll ?? 0) yaw=\(f.yaw ?? 0) pitch=\(f.pitch ?? 0)")
            savePNG(Renderer.renderLandmarkOverlay(image: image, face: f),
                    to: outputDir.appendingPathComponent("01_landmarks.png"))
        }

        // 2. 四算法
        var results: [AlgorithmKind: PipelineResult] = [:]
        for kind in AlgorithmKind.allCases {
            let r = try await YihanPipeline.run(image: image, algorithm: kind, params: params)
            results[kind] = r
            let t = r.timing.map { "\($0.key) \(String(format: "%.0f", $0.value))ms" }.joined(separator: " · ")
            print("[\(kind.rawValue)] 全量轮廓 \(r.fullContours.count) → 保留 \(r.reducedContours.count) · 单线 \(r.singlePath.count) 点 · 桥接 \(r.bridgeRanges.count) 处 · 三角 \(r.triangles.count) · 排线 \(r.hatchLines.count) · \(t)")
            savePNG(Renderer.renderArtwork(result: r, params: params),
                    to: outputDir.appendingPathComponent("03_\(kind.rawValue).png"))
        }

        guard let single = results[.singleLine] else { exit(1) }

        // 3. 三联帧：完整线条 → 删减 → 单线一笔
        let sheetSize = CGSize(width: 320, height: 440)
        let srcSize = CGSize(width: single.grayWidth, height: single.grayHeight)
        let fullSheet = Renderer.renderContourSheet(contours: single.fullContours, sourceSize: srcSize, canvasSize: sheetSize, framed: true)
        let reducedSheet = Renderer.renderContourSheet(contours: single.reducedContours, sourceSize: srcSize, canvasSize: sheetSize, framed: true)
        let finalSheet = Renderer.renderArtwork(result: single, params: params, canvasSize: sheetSize, showFrame: true)
        savePNG(Renderer.composeRow(images: [fullSheet, reducedSheet, finalSheet],
                                    labels: ["完整线条", "删减取舍", "单线一笔"]),
                to: outputDir.appendingPathComponent("04_triptych.png"))

        // 4. 四算法并排
        let algs = AlgorithmKind.allCases
        let algImages = algs.compactMap { Renderer.renderArtwork(result: results[$0]!, params: params, canvasSize: sheetSize, showFrame: true) }
        savePNG(Renderer.composeRow(images: algImages, labels: algs.map(\.rawValue)),
                to: outputDir.appendingPathComponent("05_four_algorithms.png"))

        // 5. SVG
        let svg = Renderer.buildSVG(result: single, params: params)
        try? svg.write(to: outputDir.appendingPathComponent("06_single_line.svg"), atomically: true, encoding: .utf8)

        print("输出目录: \(outputDir.path)")
    }
}
