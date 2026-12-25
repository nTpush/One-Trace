import SwiftUI

struct HomeView: View {
    @State private var appeared = false
    @State private var lineProgress: CGFloat = 0

    let openCreate: () -> Void
    let openGallery: () -> Void
    let openInfo: () -> Void

    private static let titles = ["一根线", "一句话", "留下一个人"]
    private static let inkEase = Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 1.35)

    var body: some View {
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
                            .opacity(appeared ? 1 : 0)
                            .offset(y: appeared ? 0 : 10)
                            .animation(Theme.ease.delay(0.2 + Double(index) * 0.17), value: appeared)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.outerMargin + 6)

            Spacer(minLength: 48)

            VStack(spacing: 12) {
                QuietButton(text: "开始创作", primary: true, expands: true, action: openCreate)
                QuietButton(text: "作品集", expands: true, action: openGallery)
            }
            .padding(.horizontal, Theme.outerMargin)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 8)
            .animation(Theme.ease.delay(0.68), value: appeared)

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
            .animation(Theme.ease.delay(0.9), value: appeared)

            QuietTextButton(text: "关于与隐私", action: openInfo)
                .padding(.bottom, Theme.bottomPadding - 12)
                .opacity(appeared ? 1 : 0)
                .animation(Theme.ease.delay(1.0), value: appeared)
        }
        .background(Theme.paper)
        .navigationBarHidden(true)
        .onAppear {
            withAnimation(nil) {
                appeared = false
                lineProgress = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                appeared = true
                lineProgress = 1
            }
        }
    }
}
