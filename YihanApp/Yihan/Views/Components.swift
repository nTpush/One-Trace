import SwiftUI
import UIKit

/// 顶部极轻一行：印章与页码
struct TopBar: View {
    let title: String
    let index: String?
    var animateSeal: Bool = false
    var dark: Bool = false
    var backLabel: String? = nil
    var onBack: (() -> Void)? = nil
    @State private var sealIn = false

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                Rectangle()
                    .fill(dark ? Color.white : Color.black)
                    .frame(width: 22, height: 22)
                    .mask(VerticalWipe(amount: animateSeal ? (sealIn ? 1 : 0) : 1))
                    .animation(Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 0.7), value: sealIn)
                Text("痕")
                    .font(.custom("Songti SC", size: 14))
                    .foregroundColor(dark ? Color.black : Color.white)
                    .opacity(animateSeal ? (sealIn ? 1 : 0) : 1)
                    .animation(Theme.ease.delay(0.32), value: sealIn)
            }

            if let backLabel, let onBack {
                Button(action: onBack) {
                    Text(backLabel)
                        .font(.custom("Songti SC", size: 12))
                        .tracking(2)
                        .foregroundColor(dark ? Theme.paper : Theme.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(QuietPressStyle())
            }

            Spacer(minLength: 0)

            if let index {
                Text(index)
                    .font(.system(size: 10, weight: .regular))
                    .tracking(2)
                    .foregroundColor(dark ? Theme.wallMuted : Theme.muted)
            }

            Text(title)
                .font(.custom("Songti SC", size: 12))
                .tracking(2)
                .foregroundColor(dark ? Theme.paper : Theme.ink)
        }
        .padding(.horizontal, Theme.outerMargin)
        .frame(minHeight: 54)
        .onAppear {
            guard animateSeal else { return }
            withAnimation(nil) { sealIn = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation { sealIn = true }
            }
        }
    }
}

/// 统一的白纸版心：按可用宽高自适应，避免不同页面各自计算造成比例漂移
struct StageCanvas<Content: View>: View {
    var showsMarks: Bool = false
    var marksVisible: Bool = true
    let content: (CGSize) -> Content

    init(
        showsMarks: Bool = false,
        marksVisible: Bool = true,
        @ViewBuilder content: @escaping (CGSize) -> Content
    ) {
        self.showsMarks = showsMarks
        self.marksVisible = marksVisible
        self.content = content
    }

    var body: some View {
        GeometryReader { geo in
            let horizontalLimit = min(Theme.stageMaxWidth, geo.size.width * 0.84)
            let verticalLimit = max(1, geo.size.height - (showsMarks ? 28 : 12))
            let width = max(1, min(horizontalLimit, verticalLimit / Theme.stageAspectRatio))
            let height = width * Theme.stageAspectRatio
            let inner = CGSize(width: max(1, width - 2), height: max(1, height - 2))

            ZStack {
                if showsMarks {
                    RegistrationMarks()
                        .frame(width: width + 22, height: height + 22)
                        .opacity(marksVisible ? 1 : 0)
                        .scaleEffect(marksVisible ? 1 : 1.025)
                }

                Rectangle()
                    .strokeBorder(Color.black, lineWidth: Theme.frameLine)
                    .frame(width: width, height: height)

                content(inner)
                    .frame(width: inner.width, height: inner.height)
                    .clipped()
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

private struct RegistrationMarks: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                let inset: CGFloat = 5
                let length: CGFloat = 5
                let rect = CGRect(x: inset, y: inset,
                                  width: geo.size.width - inset * 2,
                                  height: geo.size.height - inset * 2)

                p.move(to: CGPoint(x: rect.minX, y: rect.minY + length))
                p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.minX + length, y: rect.minY))

                p.move(to: CGPoint(x: rect.maxX - length, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + length))

                p.move(to: CGPoint(x: rect.minX, y: rect.maxY - length))
                p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.minX + length, y: rect.maxY))

                p.move(to: CGPoint(x: rect.maxX - length, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - length))
            }
            .stroke(Theme.faint, lineWidth: 0.5)
        }
    }
}

/// 画框下方的一行安静说明，固定高度避免文字变化带动布局
struct PageCaption: View {
    let text: String
    var dark: Bool = false

    var body: some View {
        Text(text)
            .font(Theme.quoteFont)
            .tracking(3)
            .foregroundColor(dark ? Theme.wallMuted : Theme.muted)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, minHeight: 34)
            .padding(.horizontal, Theme.outerMargin)
    }
}

/// 克制的按落反馈：无回弹，只轻微沉降
struct QuietPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(Theme.ease, value: configuration.isPressed)
    }
}

/// 细线文字按钮；支持等宽排列，避免长文案挤出屏幕
struct QuietButton: View {
    let text: String
    var active: Bool = false
    var primary: Bool = false
    var dark: Bool = false
    var expands: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.custom("Songti SC", size: 13))
                .tracking(1.5)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .foregroundColor(filled ? fillForeground : outlineForeground)
                .padding(.horizontal, expands ? 6 : 12)
                .frame(
                    minWidth: expands ? 0 : 80,
                    maxWidth: expands ? .infinity : nil,
                    minHeight: 42
                )
                .background(filled ? fillColor : Color.clear)
                .overlay(
                    Rectangle()
                        .strokeBorder(outlineForeground, lineWidth: Theme.hairlineWidth)
                        .opacity(primary ? 0 : (dark ? 0.65 : 1))
                )
                // 整块按钮都可点，不只是文字
                .contentShape(Rectangle())
        }
        .buttonStyle(QuietPressStyle())
    }

    private var filled: Bool { active || primary }
    private var fillColor: Color { dark ? Theme.paper : Color.black }
    private var fillForeground: Color { dark ? Color.black : Color.white }
    private var outlineForeground: Color { dark ? Theme.paper : Color.black }
}

/// 纯黑白细线进度：无数字、无回弹，墨点只向前
struct InkProgressRail: View {
    let progress: Double
    let stages: [String]
    var activeIndex: Int = 0
    var showsLabels: Bool = true

    static let railEase = Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 0.85)

    var body: some View {
        VStack(spacing: 9) {
            if showsLabels {
                HStack(spacing: 0) {
                    ForEach(Array(stages.enumerated()), id: \.offset) { idx, name in
                        Text(name)
                            .font(.custom("Songti SC", size: 10))
                            .tracking(3)
                            .foregroundColor(idx == activeIndex ? Theme.ink : Theme.faint)
                            .frame(maxWidth: .infinity)
                            .animation(Theme.ease, value: activeIndex)
                    }
                }
            }

            GeometryReader { geo in
                let w = geo.size.width
                let p = min(1, max(0, progress)) * w
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(width: w, height: 0.5)

                    Rectangle()
                        .fill(Theme.ink)
                        .frame(width: p, height: 1)

                    ForEach(Array(stages.enumerated()), id: \.offset) { idx, _ in
                        let x = w * Double(idx) / Double(max(1, stages.count - 1))
                        Rectangle()
                            .fill(idx <= activeIndex ? Theme.ink : Theme.faint)
                            .frame(width: 0.5, height: 5)
                            .position(x: x, y: 0.5)
                    }

                    Rectangle()
                        .fill(Theme.ink)
                        .frame(width: 3, height: 3)
                        .position(x: p, y: 0.5)
                }
                .frame(width: w, height: 8)
            }
            .frame(height: 8)
        }
        .animation(Self.railEase, value: progress)
    }
}

/// 自上而下的显影遮罩
struct VerticalWipe: View {
    let amount: CGFloat

    var body: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(Color.black)
                .frame(width: geo.size.width, height: max(0, geo.size.height * amount))
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
    }
}

/// 纯展墙背景：只留极淡的墙面与柔光，不见地板
struct StudioBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            Image("wall")
                .resizable()
                .scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// 统一的 A4 悬挂展台：纸张居中悬于墙面，单向柔影，成画页与作品集详情共用
struct PosterStage: View {
    let image: UIImage?
    var onQuoteTap: (() -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            let ratio = PosterRenderer.width / PosterRenderer.height
            let availW = max(1, geo.size.width - 56)
            let availH = max(1, geo.size.height - 72)
            let width = min(availW, availH * ratio)
            let height = width / ratio
            let centerX = geo.size.width / 2
            let centerY = geo.size.height / 2

            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: width, height: height)
                        .shadow(color: Color.black.opacity(0.07), radius: 3, x: 2, y: 3)
                        .shadow(color: Color.black.opacity(0.14), radius: 22, x: 9, y: 16)
                        .overlay(
                            Rectangle()
                                .strokeBorder(Color.black.opacity(0.07), lineWidth: 0.5)
                        )

                    if let onQuoteTap {
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: width, height: height * 0.22)
                            .position(x: centerX, y: centerY + height * 0.34)
                            .onTapGesture(perform: onQuoteTap)
                    }
                } else {
                    Rectangle()
                        .fill(Theme.paper)
                        .frame(width: width, height: height)
                        .shadow(color: Color.black.opacity(0.07), radius: 3, x: 2, y: 3)
                        .shadow(color: Color.black.opacity(0.14), radius: 22, x: 9, y: 16)
                        .overlay(
                            ZStack {
                                Rectangle().strokeBorder(Color.black.opacity(0.07), lineWidth: 0.5)
                                Text("痕")
                                    .font(.custom("Songti SC", size: 18))
                                    .foregroundColor(Theme.faint)
                            }
                        )
                }
            }
            .position(x: centerX, y: centerY)
        }
    }
}

/// 展墙页底部极轻的过渡，让文字在任何光线下都清楚，不形成可见断层
struct StudioControlBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color.white.opacity(0.0), Color.white.opacity(0.32)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// 页脚纯文字动作：无边框、无填充，仅以墨色与极细下划线区分主次
struct QuietTextButton: View {
    let text: String
    var emphasis: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(text)
                    .font(.custom("Songti SC", size: 12))
                    .tracking(2)
                    .foregroundColor(emphasis ? Theme.ink : Theme.muted)
                Rectangle()
                    .fill(emphasis ? Theme.ink : Color.clear)
                    .frame(width: emphasis ? 22 : 0, height: 0.5)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietPressStyle())
    }
}

/// 保存结果与错误共用的轻提示，不遮挡海报主体
struct StatusNotice: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.quoteFont)
            .tracking(3)
            .foregroundColor(.black)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Color.white.opacity(0.94))
            .overlay(Rectangle().strokeBorder(Color.black.opacity(0.18), lineWidth: Theme.hairlineWidth))
            .transition(.opacity)
            .allowsHitTesting(false)
    }
}

/// 极细刻度滑杆
struct HairlineSlider: View {
    let title: String
    @Binding var value: Double
    var dark: Bool = false
    let onChange: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(title)
                    .font(Theme.labelFont)
                    .tracking(2)
                    .foregroundColor(dark ? Theme.wallMuted : Theme.muted)
                Spacer()
            }
            Slider(value: $value, in: 0...1)
                .accentColor(dark ? Theme.paper : .black)
                .onChange(of: value) { _, _ in onChange() }
        }
        .padding(.horizontal, Theme.outerMargin)
    }
}
