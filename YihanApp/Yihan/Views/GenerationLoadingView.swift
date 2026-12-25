import SwiftUI

/// 生成时的落笔显影：一条细线随真实进度在黑框内生长，下方细线进度同步前行
/// 纯黑白、无转圈、无百分比、无回弹
struct GenerationLoadingView: View {
    let stage: String
    let progress: Double

    private static let stages = ["识别", "取线", "取舍", "落墨", "成画"]

    private var activeIndex: Int {
        Self.stages.firstIndex(of: stage) ?? 0
    }

    var body: some View {
        ZStack {
            Theme.paper
                .ignoresSafeArea()

            VStack(spacing: 30) {
                ZStack {
                    Rectangle()
                        .strokeBorder(Color.black, lineWidth: Theme.frameLine)
                        .frame(width: 156, height: 204)

                    // 印版定位角标
                    cornerMarks
                        .frame(width: 172, height: 220)

                    strokePath
                        .trim(from: 0, to: CGFloat(min(1, max(0, progress))))
                        .stroke(Color.black, lineWidth: 1.15)
                        .frame(width: 108, height: 156)
                }

                VStack(spacing: 18) {
                    Text("落笔中")
                        .font(Theme.quoteFont)
                        .tracking(6)
                        .foregroundColor(Theme.ink)

                    InkProgressRail(
                        progress: progress,
                        stages: Self.stages,
                        activeIndex: activeIndex
                    )
                    .frame(width: 248)
                }
            }
        }
        .animation(InkProgressRail.railEase, value: progress)
    }

    /// 一条有起落与转折的线，呼应「一痕」
    private var strokePath: Path {
        Path { p in
            p.move(to: CGPoint(x: 16, y: 140))
            p.addCurve(to: CGPoint(x: 50, y: 48), control1: CGPoint(x: 22, y: 102), control2: CGPoint(x: 30, y: 54))
            p.addCurve(to: CGPoint(x: 82, y: 114), control1: CGPoint(x: 70, y: 42), control2: CGPoint(x: 68, y: 116))
            p.addCurve(to: CGPoint(x: 96, y: 20), control1: CGPoint(x: 92, y: 112), control2: CGPoint(x: 90, y: 50))
        }
    }

    private var cornerMarks: some View {
        Path { p in
            let g: CGFloat = 8
            let l: CGFloat = 8
            let w: CGFloat = 156
            let h: CGFloat = 204
            let ox = (172 - w) / 2
            let oy = (220 - h) / 2
            p.move(to: CGPoint(x: ox + g, y: oy + g + l))
            p.addLine(to: CGPoint(x: ox + g, y: oy + g))
            p.addLine(to: CGPoint(x: ox + g + l, y: oy + g))

            p.move(to: CGPoint(x: ox + w - g - l, y: oy + g))
            p.addLine(to: CGPoint(x: ox + w - g, y: oy + g))
            p.addLine(to: CGPoint(x: ox + w - g, y: oy + g + l))

            p.move(to: CGPoint(x: ox + g, y: oy + h - g - l))
            p.addLine(to: CGPoint(x: ox + g, y: oy + h - g))
            p.addLine(to: CGPoint(x: ox + g + l, y: oy + h - g))

            p.move(to: CGPoint(x: ox + w - g - l, y: oy + h - g))
            p.addLine(to: CGPoint(x: ox + w - g, y: oy + h - g))
            p.addLine(to: CGPoint(x: ox + w - g, y: oy + h - g - l))
        }
        .stroke(Theme.faint, lineWidth: 0.5)
    }
}
