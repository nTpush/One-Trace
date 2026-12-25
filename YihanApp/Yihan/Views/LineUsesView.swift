import SwiftUI

/// 成画页延伸出的「一根线的用处」：以文字与逐段显影的动画，说明这根线可以走到哪里
struct LineUsesView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var strokeProgress: CGFloat = 0

    let onBack: () -> Void

    private struct UseItem {
        let number: String
        let title: String
        let body: String
    }

    private static let numberFont = Font.system(size: 10, weight: .regular)
    private static let headingFont = Font.custom("Songti SC", size: 15)

    private func usesSection(_ item: UseItem, delay: Double) -> some View {
        UsesReveal(active: appeared, delay: delay) {
            VStack(alignment: .leading, spacing: 8) {
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 0.5)

                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(item.number)
                        .font(Self.numberFont)
                        .tracking(2)
                        .foregroundColor(Theme.faint)
                    Text(item.title)
                        .font(Self.headingFont)
                        .tracking(3)
                        .foregroundColor(Theme.ink)
                }

                Text(item.body)
                    .font(Theme.bodyFont)
                    .foregroundColor(Theme.muted)
                    .lineSpacing(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 18)
        }
    }

    private static let uses: [UseItem] = [
        UseItem(
            number: "01",
            title: "纸上",
            body: "印成 A4，题跋与印痕同在。是一张可以收起来、也可以送出去的藏品。"
        ),
        UseItem(
            number: "02",
            title: "布上",
            body: "把海报覆在水溶衬下，用缝纫机自由针法顺着线一针一针走完。它便成了布面上的一道针迹，落针从发际或肩线起，收在暗处。"
        ),
        UseItem(
            number: "03",
            title: "身上与物件上",
            body: "转印成单线纹身，压成橡皮章或火漆封蜡，也可以照着弯成一根金属丝。"
        )
    ]

    var body: some View {
        ZStack {
            Theme.paper

            VStack(spacing: 0) {
                TopBar(title: "一根线", index: nil, backLabel: "返回", onBack: onBack)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        UsesStroke(progress: strokeProgress)
                            .frame(height: 44)
                            .padding(.top, 8)
                            .padding(.bottom, 12)

                        UsesReveal(active: appeared, delay: 0.10) {
                            Text("这根线，能去哪")
                                .font(Theme.pageFont)
                                .tracking(4)
                                .foregroundColor(Theme.ink)
                        }

                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(height: 0.5)
                            .padding(.vertical, 16)
                            .opacity(appeared ? 1 : 0)
                            .animation(Theme.ease.delay(0.24), value: appeared)

                        UsesReveal(active: appeared, delay: 0.28) {
                            Text("把一个人减到只剩一根线，用最少的痕迹，确认「我曾这样被看见过」。这一根线，还可以走到这些地方。")
                                .font(Theme.bodyFont)
                                .foregroundColor(Theme.muted)
                                .lineSpacing(7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        ForEach(Array(Self.uses.enumerated()), id: \.offset) { index, item in
                            usesSection(item, delay: 0.48 + Double(index) * 0.24)
                        }

                        UsesReveal(active: appeared, delay: 1.32) {
                            VStack(alignment: .leading, spacing: 8) {
                                Rectangle()
                                    .fill(Theme.hairline)
                                    .frame(height: 0.5)

                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text("注")
                                        .font(.system(size: 10, weight: .regular))
                                        .tracking(2)
                                        .foregroundColor(Theme.faint)
                                    Text("一点实在话")
                                        .font(.custom("Songti SC", size: 15))
                                        .tracking(3)
                                        .foregroundColor(Theme.ink)
                                }

                                Text("这是一条不抬笔的连续路径。若线迹太密、下针挤在一起，把「取舍程度」调高一点，线会松下来。")
                                    .font(Theme.bodyFont)
                                    .foregroundColor(Theme.muted)
                                    .lineSpacing(7)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.top, 18)
                        }

                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(height: 0.5)
                            .padding(.top, 20)
                            .padding(.bottom, 16)
                            .opacity(appeared ? 1 : 0)
                            .animation(Theme.ease.delay(1.5), value: appeared)

                        UsesReveal(active: appeared, delay: 1.56) {
                            Text("所有识别、取舍与渲染都在你的手机上完成。接下来拿它做什么，由你决定。")
                                .font(Theme.quoteFont)
                                .tracking(2)
                                .foregroundColor(Theme.ink)
                                .lineSpacing(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        QuietButton(text: "回到成画", expands: true, action: onBack)
                            .padding(.top, 24)
                            .opacity(appeared ? 1 : 0)
                            .animation(Theme.ease.delay(1.72), value: appeared)
                    }
                    .padding(.horizontal, Theme.outerMargin)
                    .padding(.bottom, Theme.bottomPadding + 24)
                }
            }
        }
        .preferredColorScheme(.light)
        .navigationBarHidden(true)
        .onAppear {
            withAnimation(nil) {
                appeared = false
                strokeProgress = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                if reduceMotion {
                    withAnimation(nil) {
                        appeared = true
                        strokeProgress = 1
                    }
                } else {
                    appeared = true
                    withAnimation(Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 2.4).delay(0.08)) {
                        strokeProgress = 1
                    }
                }
            }
        }
    }
}

/// 文字逐段显影：柔边自上而下 + 轻微上浮，无回弹
private struct UsesReveal<Content: View>: View {
    let active: Bool
    let delay: Double
    @ViewBuilder let content: Content

    var body: some View {
        content
            .opacity(active ? 1 : 0)
            .offset(y: active ? 0 : 10)
            .mask(SoftWipeMask(progress: active ? 1 : 0))
            .animation(
                Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 0.85).delay(delay),
                value: active
            )
    }
}

/// 页首一根自己走完的连续线：呼应「一痕」
private struct UsesStroke: View {
    let progress: CGFloat

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { p in
                p.move(to: CGPoint(x: 0, y: h * 0.68))
                p.addCurve(to: CGPoint(x: w * 0.24, y: h * 0.30),
                           control1: CGPoint(x: w * 0.08, y: h * 0.26),
                           control2: CGPoint(x: w * 0.16, y: h * 0.44))
                p.addCurve(to: CGPoint(x: w * 0.48, y: h * 0.58),
                           control1: CGPoint(x: w * 0.34, y: h * 0.12),
                           control2: CGPoint(x: w * 0.42, y: h * 0.78))
                p.addCurve(to: CGPoint(x: w * 0.74, y: h * 0.38),
                           control1: CGPoint(x: w * 0.58, y: h * 0.40),
                           control2: CGPoint(x: w * 0.66, y: h * 0.16))
                p.addCurve(to: CGPoint(x: w, y: h * 0.52),
                           control1: CGPoint(x: w * 0.84, y: h * 0.62),
                           control2: CGPoint(x: w * 0.92, y: h * 0.66))
            }
            .trim(from: 0, to: max(0, min(1, progress)))
            .stroke(Color.black, style: StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round))
        }
    }
}
