import SwiftUI

struct AlgorithmView: View {
    @EnvironmentObject var store: AppStore

    @State private var phase = 0
    @State private var revealProgress: Double = 0
    @State private var scanPosition: CGFloat = 0
    @State private var scanAlpha: Double = 0
    @State private var marksVisible = false
    @State private var compare = false
    @State private var divider: CGFloat = 0.5
    @State private var showTuning = false
    @State private var revealTask: Task<Void, Never>?
    @State private var regenerationTask: Task<Void, Never>?

    private static let stages = ["完整", "取舍", "落墨"]
    private static let scanEase = Animation.timingCurve(0.4, 0, 0.6, 1, duration: 1.25)

    let onFinish: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: PageTitle.algorithm.rawValue, index: "04 / 06",
                   backLabel: "返回", onBack: onBack)

            StageCanvas(showsMarks: true, marksVisible: marksVisible) { size in
                ZStack {
                    Theme.paper
                    stageImages(size: size)
                    scanLine(size: size)
                    editionLabel(size: size)

                    if compare {
                        CompareCurtain(
                            source: store.source,
                            artwork: store.currentArtwork,
                            divider: $divider,
                            size: size
                        )
                        .transition(.opacity)
                    } else {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture(perform: finishReveal)
                    }

                    if store.isProcessing {
                        Text("落笔中")
                            .font(Theme.quoteFont)
                            .tracking(4)
                            .foregroundColor(Theme.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Theme.paper)
                    }
                }
                .frame(width: size.width, height: size.height)
            }
            .animation(Theme.ease, value: marksVisible)

            InkProgressRail(
                progress: revealProgress,
                stages: Self.stages,
                activeIndex: phase
            )
            .padding(.horizontal, Theme.outerMargin + 6)

            PageCaption(text: caption)

            if showTuning {
                HairlineSlider(title: "取舍程度", value: $store.params.reduction) {
                    scheduleRegeneration()
                }
                .padding(.bottom, 10)
                .transition(.opacity)
            }

            VStack(spacing: 10) {
                AlgorithmSelector(onSelect: startReveal)

                HStack(spacing: 6) {
                    QuietButton(text: "对比", active: compare, expands: true, action: toggleCompare)
                    QuietButton(text: "笔法", active: showTuning, expands: true) {
                        withAnimation(Theme.ease) { showTuning.toggle() }
                    }
                    QuietButton(text: "重新落笔", expands: true) {
                        Task {
                            guard await store.recast() else { return }
                            startReveal()
                        }
                    }
                    QuietButton(text: "看海报", primary: true, expands: true, action: onFinish)
                }
            }
            .disabled(store.isProcessing)
            .opacity(store.isProcessing ? 0.45 : 1)
            .padding(.horizontal, Theme.outerMargin)
            .padding(.bottom, Theme.bottomPadding)
        }
        .background(Theme.paper)
        .navigationBarHidden(true)
        .onAppear {
            marksVisible = true
            startReveal()
        }
        .onDisappear {
            revealTask?.cancel()
            regenerationTask?.cancel()
        }
    }

    private var caption: String {
        if let error = store.errorMessage, !error.isEmpty { return error }
        return compare ? "拖动中线 · 对照原片" : "轻点画面 · 即刻落定"
    }

    @ViewBuilder
    private func stageImages(size: CGSize) -> some View {
        ZStack {
            if let full = store.fullLinesImage {
                Image(uiImage: full)
                    .resizable()
                    .scaledToFit()
                    .opacity(phase == 0 ? 1 : 0)
            }
            if let reduced = store.reducedLinesImage {
                Image(uiImage: reduced)
                    .resizable()
                    .scaledToFit()
                    .opacity(phase == 1 ? 1 : 0)
            }
            if let artwork = store.currentArtwork {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFit()
                    .opacity(phase == 2 ? 1 : 0)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .animation(Theme.ease, value: phase)
    }

    @ViewBuilder
    private func scanLine(size: CGSize) -> some View {
        if scanAlpha > 0 {
            let y = 10 + (size.height - 20) * scanPosition
            HStack(spacing: 0) {
                Rectangle()
                    .fill(Color.black)
                    .frame(width: 3, height: 3)
                Rectangle()
                    .fill(Color.black)
                    .frame(width: size.width - 3, height: 0.6)
            }
            .position(x: size.width / 2, y: y)
            .opacity(scanAlpha)
            .allowsHitTesting(false)
        }
    }

    private func editionLabel(size: CGSize) -> some View {
        HStack {
            Text(String(format: "%02d / 03  %@", phase + 1, Self.stages[phase]))
            Spacer()
            Text("一痕")
        }
        .font(.custom("Songti SC", size: 9))
        .tracking(2)
        .foregroundColor(Theme.faint)
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .allowsHitTesting(false)
    }

    // MARK: - 动效与重算

    private func startReveal() {
        guard !store.isProcessing else { return }
        revealTask?.cancel()
        withAnimation(nil) {
            compare = false
            phase = 0
            revealProgress = 0.02
            scanPosition = 0
            scanAlpha = 0
        }
        revealTask = Task {
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(Theme.ease) { scanAlpha = 0.9 }

            withAnimation(Self.scanEase) {
                scanPosition = 1
                revealProgress = 0.34
            }
            try? await Task.sleep(nanoseconds: 1_280_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(Theme.ease) {
                phase = 1
                revealProgress = 0.58
            }
            try? await Task.sleep(nanoseconds: 260_000_000)
            guard !Task.isCancelled else { return }

            withAnimation(Self.scanEase) {
                scanPosition = 0
                revealProgress = 0.82
            }
            try? await Task.sleep(nanoseconds: 1_280_000_000)
            guard !Task.isCancelled else { return }
            finishReveal()
        }
    }

    private func finishReveal() {
        guard !store.isProcessing else { return }
        revealTask?.cancel()
        withAnimation(Self.scanEase) {
            phase = 2
            revealProgress = 1
            scanAlpha = 0
        }
    }

    private func scheduleRegeneration() {
        regenerationTask?.cancel()
        regenerationTask = Task {
            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled else { return }
            await store.regenerateCurrent()
            guard !Task.isCancelled else { return }
            // 调笔法后直接停在最终稿，不重播三段扫描动画，让滑杆变化即时可见
            withAnimation(nil) { compare = false }
            finishReveal()
        }
    }

    private func toggleCompare() {
        revealTask?.cancel()
        withAnimation(nil) {
            scanAlpha = 0
            phase = 2
            revealProgress = 1
        }
        withAnimation(Theme.ease) {
            if compare {
                compare = false
            } else {
                divider = 0.08
                compare = true
            }
        }
        if compare {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                withAnimation(Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 0.6)) {
                    divider = 0.5
                }
            }
        }
    }
}

private struct AlgorithmSelector: View {
    @EnvironmentObject var store: AppStore
    @Namespace private var namespace
    let onSelect: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(AlgorithmKind.allCases.enumerated()), id: \.element) { index, kind in
                Button {
                    store.selectAlgorithm(kind)
                    onSelect()
                } label: {
                    Text(kind.rawValue)
                        .font(Theme.labelFont)
                        .tracking(1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundColor(kind == store.algorithm ? .white : Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            ZStack {
                                if kind == store.algorithm {
                                    Rectangle()
                                        .fill(Color.black)
                                        .matchedGeometryEffect(id: "selection", in: namespace)
                                }
                            }
                        )
                        .overlay(alignment: .leading) {
                            if index > 0 {
                                Rectangle()
                                    .fill(Theme.hairline)
                                    .frame(width: 0.5, height: 12)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .animation(Theme.ease, value: store.algorithm)
        .overlay(Rectangle().strokeBorder(Theme.hairline, lineWidth: Theme.hairlineWidth))
    }
}

private struct CompareCurtain: View {
    let source: UIImage?
    let artwork: UIImage?
    @Binding var divider: CGFloat
    let size: CGSize

    var body: some View {
        let x = size.width * divider
        ZStack {
            if let source {
                Image(uiImage: source)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size.width, height: size.height)
                    .mask(
                        Rectangle()
                            .frame(width: x)
                            .frame(width: size.width, height: size.height, alignment: .leading)
                    )
            }
            if let artwork {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size.width, height: size.height)
                    .mask(
                        Rectangle()
                            .frame(width: max(0, size.width - x))
                            .frame(width: size.width, height: size.height, alignment: .trailing)
                    )
            }

            Rectangle()
                .fill(Color.black)
                .frame(width: 0.6, height: size.height)
                .position(x: x, y: size.height / 2)

            Rectangle()
                .fill(Color.black)
                .frame(width: 12, height: 12)
                .position(x: x, y: size.height / 2)

            curtainLabel("原片", x: 24, y: size.height - 18)
            curtainLabel("一痕", x: size.width - 24, y: size.height - 18)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    divider = min(0.92, max(0.08, value.location.x / max(1, size.width)))
                }
        )
    }

    private func curtainLabel(_ text: String, x: CGFloat, y: CGFloat) -> some View {
        Text(text)
            .font(.custom("Songti SC", size: 9))
            .tracking(2)
            .foregroundColor(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.black)
            .position(x: x, y: y)
    }
}
