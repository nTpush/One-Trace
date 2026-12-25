import SwiftUI

struct FullLinesView: View {
    @EnvironmentObject var store: AppStore
    @State private var selected: Landmark?
    @State private var markerPosition: CGPoint = .zero
    @State private var pulseKey = 0
    @State private var leaving = false
    @State private var sweep: CGFloat = 0

    let onNext: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: PageTitle.fullLines.rawValue, index: "03 / 06",
                   backLabel: "返回", onBack: onBack)

            StageCanvas { size in
                ZStack {
                    Theme.paper

                    if let image = store.fullLinesImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                    } else if let source = store.source {
                        Image(uiImage: source)
                            .resizable()
                            .scaledToFit()
                    }

                    if !leaving {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { point in
                                handleTap(point, canvas: size)
                            }
                    }

                    if let selected {
                        PointMarker(
                            position: markerPosition,
                            text: "#\(selected.index)  \(selected.label)",
                            pulseKey: pulseKey,
                            bounds: size
                        )
                        .allowsHitTesting(false)
                    }

                    if leaving {
                        Rectangle()
                            .fill(Color.black)
                            .frame(width: size.width, height: 0.8)
                            .position(x: size.width / 2, y: size.height * sweep)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: size.width, height: size.height)
            }

            PageCaption(text: selected == nil ? "轻点画面 · 查看识别落点" : "识别落点 · 仅供查看")

            QuietButton(text: "取舍", primary: true, expands: true, action: advance)
                .padding(.horizontal, Theme.outerMargin)
                .padding(.bottom, Theme.bottomPadding)
        }
        .background(Theme.paper)
        .navigationBarHidden(true)
    }

    private func advance() {
        guard !leaving else { return }
        leaving = true
        withAnimation(Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.34)) {
            sweep = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36, execute: onNext)
    }

    /// 原图像素 → 560×700 线稿 → 当前版心，与 Renderer.renderArtwork 保持一致
    private func handleTap(_ point: CGPoint, canvas: CGSize) {
        guard let result = store.results[.singleLine],
              let face = result.face else { return }

        let sheet = CGSize(width: 560, height: 700)
        let padding: CGFloat = 16
        let sourceScale = min(
            (sheet.width - padding * 2) / max(1, result.imageSize.width),
            (sheet.height - padding * 2) / max(1, result.imageSize.height)
        )
        let originX = (sheet.width - result.imageSize.width * sourceScale) / 2
        let originY = (sheet.height - result.imageSize.height * sourceScale) / 2
        let fit = min(canvas.width / sheet.width, canvas.height / sheet.height)
        let offsetX = (canvas.width - sheet.width * fit) / 2
        let offsetY = (canvas.height - sheet.height * fit) / 2

        func toView(_ landmark: CGPoint) -> CGPoint {
            CGPoint(
                x: offsetX + (originX + landmark.x * sourceScale) * fit,
                y: offsetY + (originY + landmark.y * sourceScale) * fit
            )
        }

        guard let nearest = face.landmarks.min(by: { lhs, rhs in
            let a = toView(lhs.point)
            let b = toView(rhs.point)
            return hypot(a.x - point.x, a.y - point.y) < hypot(b.x - point.x, b.y - point.y)
        }) else { return }

        withAnimation(Theme.ease) {
            selected = nearest
            markerPosition = toView(nearest.point)
        }
        pulseKey += 1
    }
}

/// 落点标记：墨点、扩散墨环、细引线与编号标牌
private struct PointMarker: View {
    let position: CGPoint
    let text: String
    let pulseKey: Int
    let bounds: CGSize

    @State private var ringExpanded = false

    private var labelOffset: CGSize {
        CGSize(
            width: position.x > bounds.width * 0.62 ? -108 : 16,
            height: position.y < 56 ? 24 : -30
        )
    }

    private var labelAnchor: CGPoint {
        CGPoint(
            x: position.x + labelOffset.width + (labelOffset.width < 0 ? 96 : 0),
            y: position.y + labelOffset.height + 12
        )
    }

    var body: some View {
        ZStack {
            Path { path in
                path.move(to: position)
                path.addLine(to: labelAnchor)
            }
            .stroke(Color.black.opacity(0.55), lineWidth: 0.5)

            Circle()
                .stroke(Color.black, lineWidth: 0.6)
                .frame(width: 12, height: 12)
                .scaleEffect(ringExpanded ? 2.5 : 0.5)
                .opacity(ringExpanded ? 0 : 0.85)
                .position(position)

            ZStack {
                Circle()
                    .stroke(Color.black, lineWidth: 0.7)
                    .frame(width: 11, height: 11)
                Circle()
                    .fill(Color.black)
                    .frame(width: 2.5, height: 2.5)
            }
            .position(position)

            Text(text)
                .font(Theme.labelFont)
                .tracking(1)
                .foregroundColor(.black)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white)
                .overlay(Rectangle().strokeBorder(Color.black, lineWidth: Theme.hairlineWidth))
                .position(
                    x: min(max(62, position.x + labelOffset.width + 48), bounds.width - 62),
                    y: min(max(18, position.y + labelOffset.height), bounds.height - 18)
                )
                .transition(.opacity)
        }
        .frame(width: bounds.width, height: bounds.height)
        .animation(Theme.ease, value: position)
        .onChange(of: pulseKey) { _, _ in
            withAnimation(nil) { ringExpanded = false }
            withAnimation(Animation.easeOut(duration: 0.58)) {
                ringExpanded = true
            }
        }
    }
}
