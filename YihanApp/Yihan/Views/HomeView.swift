import SwiftUI

struct HomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var lineProgress: CGFloat = 0
    @State private var strokeProgress: CGFloat = 0
    @State private var drifting = false

    let openCreate: () -> Void
    let openGallery: () -> Void
    let openInfo: () -> Void

    private static let titles = ["一根线", "一句话", "一次被看见"]
    private static let inkEase = Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 1.5)
    private static let strokeEase = Animation.timingCurve(0.33, 0, 0.12, 1, duration: 2.8)

    var body: some View {
        ZStack {
            Theme.paper
            HomePaperLight(drifting: drifting && !reduceMotion)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                TopBar(title: PageTitle.home.rawValue, index: nil, animateSeal: true)

                Spacer(minLength: 34)

                HStack(alignment: .top, spacing: 20) {
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(Color.black)
                            .frame(width: 0.7)
                            .scaleEffect(y: lineProgress, anchor: .top)
                        Circle()
                            .fill(Color.black)
                            .frame(width: 2.5, height: 2.5)
                            .opacity(lineProgress > 0.98 ? 1 : 0)
                    }
                    .frame(height: 190)
                    .padding(.top, 8)
                    .animation(Self.inkEase.delay(0.12), value: lineProgress)

                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(Self.titles.enumerated()), id: \.offset) { index, text in
                            Text(text)
                                .font(Theme.titleFont)
                                .tracking(6)
                                .fixedSize()
                                .offset(y: appeared ? 0 : 12)
                                .mask(SoftWipeMask(progress: appeared ? 1 : 0))
                                .animation(
                                    Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 0.95)
                                        .delay(0.28 + Double(index) * 0.22),
                                    value: appeared
                                )
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.outerMargin + 6)
                .background(alignment: .trailing) {
                    HomeInkSignature(progress: strokeProgress)
                        .frame(width: 148, height: 186)
                        .offset(x: 2, y: -30)
                        .opacity(0.16)
                        .offset(y: drifting && !reduceMotion ? 3 : -3)
                        .animation(Self.strokeEase.delay(0.3), value: strokeProgress)
                        .animation(
                            .easeInOut(duration: 7.5).repeatForever(autoreverses: true),
                            value: drifting
                        )
                        .allowsHitTesting(false)
                }

                Spacer(minLength: 48)

                VStack(spacing: 12) {
                    QuietButton(text: "开始创作", primary: true, expands: true, action: openCreate)
                    QuietButton(text: "作品集", expands: true, action: openGallery)
                }
                .padding(.horizontal, Theme.outerMargin)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 8)
                .animation(Theme.ease.delay(0.86), value: appeared)

                Spacer(minLength: 34)

                HStack(spacing: 0) {
                    ForEach(AlgorithmKind.allCases, id: \.self) { kind in
                        Text(kind.rawValue)
                            .font(.system(size: 10, weight: .regular))
                            .tracking(1)
                            .foregroundColor(Theme.muted)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, Theme.outerMargin)
                .padding(.bottom, 12)
                .opacity(appeared ? 1 : 0)
                .animation(Theme.ease.delay(1.05), value: appeared)

                QuietTextButton(text: "关于与隐私", action: openInfo)
                    .padding(.bottom, Theme.bottomPadding - 12)
                    .opacity(appeared ? 1 : 0)
                    .animation(Theme.ease.delay(1.15), value: appeared)
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            withAnimation(nil) {
                appeared = false
                lineProgress = 0
                strokeProgress = 0
                drifting = false
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                if reduceMotion {
                    withAnimation(nil) {
                        appeared = true
                        lineProgress = 1
                        strokeProgress = 1
                    }
                } else {
                    appeared = true
                    lineProgress = 1
                    strokeProgress = 1
                    drifting = true
                }
            }
        }
    }
}

/// 自上而下、边缘极柔的显影遮罩，让标题像被墨慢慢显出来
private struct SoftWipeMask: View {
    let progress: CGFloat

    var body: some View {
        GeometryReader { geo in
            let p = max(0, min(1, progress))
            let soft: CGFloat = 0.3
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: max(0, p * (1 + soft) - soft)),
                    .init(color: .clear, location: max(0.0001, p * (1 + soft)))
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// 极淡的展墙柔光：只在纸面右上角停留，并缓慢呼吸
private struct HomePaperLight: View {
    let drifting: Bool

    var body: some View {
        GeometryReader { geo in
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(white: 0.9).opacity(0.42),
                    Color(white: 0.97).opacity(0.12),
                    Color.white.opacity(0)
                ]),
                center: .topTrailing,
                startRadius: 0,
                endRadius: max(geo.size.width, geo.size.height) * 0.82
            )
            .scaleEffect(drifting ? 1.14 : 1.0, anchor: .topTrailing)
            .animation(.easeInOut(duration: 9).repeatForever(autoreverses: true), value: drifting)
        }
        .allowsHitTesting(false)
    }
}

/// 一笔挥就的签名式线：只画一次，之后只留下极轻的浮动
private struct HomeInkSignature: View {
    let progress: CGFloat

    var body: some View {
        GeometryReader { geo in
            Self.path(in: geo.size)
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(
                    Color.black,
                    style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round)
                )
        }
    }

    private static func path(in size: CGSize) -> Path {
        let sx = size.width / 100
        let sy = size.height / 140
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x * sx, y: y * sy)
        }
        var p = Path()
        p.move(to: pt(14, 10))
        p.addCurve(to: pt(84, 16), control1: pt(46, -8), control2: pt(76, -4))
        p.addCurve(to: pt(74, 58), control1: pt(96, 34), control2: pt(84, 46))
        p.addCurve(to: pt(40, 72), control1: pt(64, 70), control2: pt(50, 62))
        p.addCurve(to: pt(56, 86), control1: pt(46, 76), control2: pt(54, 78))
        p.addCurve(to: pt(30, 92), control1: pt(50, 92), control2: pt(38, 86))
        p.addCurve(to: pt(44, 104), control1: pt(26, 100), control2: pt(36, 104))
        p.addCurve(to: pt(20, 126), control1: pt(38, 114), control2: pt(24, 116))
        p.addCurve(to: pt(92, 132), control1: pt(40, 138), control2: pt(72, 122))
        return p
    }
}
