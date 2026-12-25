import SwiftUI

/// 动态人脸标记框：四角收拢 → 细边描出 → 扫描线掠过 → 点位按分区点亮
/// 全程黑白细线、无回弹；识别完成后归于静止
struct FaceDetectionOverlay: View {
    let face: FaceInfo?
    let imageSize: CGSize

    @State private var active = false
    @State private var settled = false
    @State private var scanProgress: CGFloat = 0
    @State private var scanVisible = false
    @State private var pointsVisible = false

    private let regionOrder = [
        "faceContour", "leftEyebrow", "rightEyebrow",
        "leftEye", "rightEye", "leftPupil", "rightPupil",
        "noseCrest", "nose", "medianLine", "outerLips", "innerLips"
    ]

    var body: some View {
        GeometryReader { geo in
            if let face, imageSize.width > 0, imageSize.height > 0 {
                let scale = min(geo.size.width / imageSize.width, geo.size.height / imageSize.height)
                let drawW = imageSize.width * scale
                let drawH = imageSize.height * scale
                let ox = (geo.size.width - drawW) / 2
                let oy = (geo.size.height - drawH) / 2

                // boundingBox 与 landmarks 都是原图像素坐标、左上角原点
                let x = face.boundingBox.origin.x * scale + ox
                let y = face.boundingBox.origin.y * scale + oy
                let w = face.boundingBox.width * scale
                let h = face.boundingBox.height * scale
                let box = CGRect(x: x, y: y, width: w, height: h)

                ZStack {
                    // 细边框：从左上角沿周界缓慢描出
                    Rectangle()
                        .trim(from: 0, to: active ? 1 : 0)
                        .stroke(Color.black.opacity(settled ? 0.42 : 0.62), lineWidth: Theme.hairlineWidth + 0.2)
                        .frame(width: w, height: h)
                        .position(CGPoint(x: box.midX, y: box.midY))
                        .animation(Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 1.15), value: active)

                    // 四角 L 形角标：由外向内收拢
                    cornerMarks(in: box)
                        .trim(from: 0, to: active ? 1 : 0)
                        .stroke(Color.black.opacity(settled ? 0.72 : 0.95), lineWidth: 1)
                        .animation(Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.65).delay(0.12), value: active)

                    // 扫描线：识别时自上而下掠过一次，落定后隐去
                    if scanVisible {
                        Rectangle()
                            .fill(Color.black.opacity(0.34))
                            .frame(width: w, height: 0.6)
                            .position(x: box.midX, y: box.minY + h * scanProgress)
                            .opacity(settled ? 0 : 1)
                            .animation(Theme.ease, value: settled)
                    }

                    // 语义点位：按分区依次浮现，落定后收为极淡
                    ForEach(face.landmarks, id: \.index) { lm in
                        let px = lm.point.x * scale + ox
                        let py = lm.point.y * scale + oy
                        let group = regionOrder.firstIndex(of: lm.region) ?? 0
                        Circle()
                            .fill(Color.black)
                            .frame(width: 2.4, height: 2.4)
                            .overlay(Circle().stroke(Color.white, lineWidth: 0.6))
                            .position(x: px, y: py)
                            .opacity(pointsVisible ? (settled ? 0.55 : 0.9) : 0)
                            .animation(
                                Theme.ease.delay(Double(group) * 0.055),
                                value: pointsVisible
                            )
                            .animation(Theme.ease, value: settled)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .onAppear { run() }
            }
        }
    }

    /// 四角角标，各由两条短边构成
    private func cornerMarks(in box: CGRect) -> Path {
        let len: CGFloat = min(16, min(box.width, box.height) * 0.09)
        var p = Path()
        // 左上
        p.move(to: CGPoint(x: box.minX, y: box.minY + len))
        p.addLine(to: CGPoint(x: box.minX, y: box.minY))
        p.addLine(to: CGPoint(x: box.minX + len, y: box.minY))
        // 右上
        p.move(to: CGPoint(x: box.maxX - len, y: box.minY))
        p.addLine(to: CGPoint(x: box.maxX, y: box.minY))
        p.addLine(to: CGPoint(x: box.maxX, y: box.minY + len))
        // 右下
        p.move(to: CGPoint(x: box.maxX, y: box.maxY - len))
        p.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
        p.addLine(to: CGPoint(x: box.maxX - len, y: box.maxY))
        // 左下
        p.move(to: CGPoint(x: box.minX + len, y: box.maxY))
        p.addLine(to: CGPoint(x: box.minX, y: box.maxY))
        p.addLine(to: CGPoint(x: box.minX, y: box.maxY - len))
        return p
    }

    private func run() {
        guard !active else { return }
        withAnimation(nil) { scanProgress = 0 }
        scanVisible = true
        active = true
        pointsVisible = true

        withAnimation(Animation.linear(duration: 1.25).delay(0.2)) {
            scanProgress = 1
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_550_000_000)
            guard !Task.isCancelled else { return }
            settled = true
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            scanVisible = false
        }
    }
}
