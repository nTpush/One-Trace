import SwiftUI

struct FinalWorkView: View {
    @EnvironmentObject var store: AppStore
    @State private var showTuning = false
    @State private var showInscribe = false
    @State private var show3D = false
    @State private var line3DData: Line3DData?
    let onLeave: () -> Void

    var body: some View {
        ZStack {
            StudioBackdrop()

            VStack(spacing: 0) {
                TopBar(title: PageTitle.finalWork.rawValue, index: "05 / 06",
                       backLabel: "返回", onBack: onLeave)

                PosterStage(image: store.posterImage) {
                    store.changeQuote()
                }

                VStack(spacing: 14) {
                    HStack(spacing: 10) {
                        Text(store.quoteDeclined ? "此刻无题" : "轻点画面 · 换一句")
                            .font(Theme.quoteFont)
                            .tracking(3)
                            .foregroundColor(Theme.muted)

                        Rectangle()
                            .fill(Theme.faint)
                            .frame(width: 0.5, height: 10)

                        Button { showInscribe = true } label: {
                            Text("自题")
                                .font(Theme.quoteFont)
                                .tracking(3)
                                .foregroundColor(Theme.ink)
                        }
                        .buttonStyle(QuietPressStyle())

                        if store.algorithm == .singleLine, store.currentResult != nil {
                            Rectangle()
                                .fill(Theme.faint)
                                .frame(width: 0.5, height: 10)

                            Button { open3D() } label: {
                                Text("立体观看")
                                    .font(Theme.quoteFont)
                                    .tracking(3)
                                    .foregroundColor(Theme.ink)
                            }
                            .buttonStyle(QuietPressStyle())
                        }
                    }

                    HStack(spacing: 0) {
                        QuietTextButton(text: "版式", emphasis: showTuning) {
                            withAnimation(Theme.ease) { showTuning.toggle() }
                        }
                        Spacer()
                        QuietTextButton(
                            text: store.isSaving ? "存入中" : (store.canSaveCurrent ? "存入相册" : "已存相册"),
                            emphasis: store.canSaveCurrent
                        ) {
                            Task { await store.saveCurrent() }
                        }
                        .disabled(store.isSaving || !store.canSaveCurrent)
                        .opacity(store.canSaveCurrent ? 1 : 0.5)
                        Spacer()
                        QuietTextButton(text: store.savedSignature == nil ? "不保存，返回" : "完成", action: onLeave)
                    }
                }
                .padding(.horizontal, Theme.outerMargin)
                .padding(.bottom, Theme.bottomPadding - 4)
                .background(StudioControlBackground())
            }

            if showTuning {
                VStack(spacing: 14) {
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 0.5)

                    HairlineSlider(title: "一笔大小", value: $store.posterLayout.margin) {
                        store.updatePoster()
                    }
                    HairlineSlider(title: "落款高低", value: $store.posterLayout.quoteOffset) {
                        store.updatePoster()
                    }

                    HStack(spacing: 28) {
                        QuietTextButton(
                            text: store.posterLayout.showLineage ? "印痕  有" : "印痕  无",
                            emphasis: store.posterLayout.showLineage
                        ) {
                            store.posterLayout.showLineage.toggle()
                            store.updatePoster()
                        }
                        QuietTextButton(
                            text: store.posterLayout.showEdition ? "版号  有" : "版号  无",
                            emphasis: store.posterLayout.showEdition
                        ) {
                            store.posterLayout.showEdition.toggle()
                            store.updatePoster()
                        }
                        Spacer()
                        QuietTextButton(text: "收起") {
                            withAnimation(Theme.ease) { showTuning = false }
                        }
                    }
                    .padding(.horizontal, Theme.outerMargin)
                }
                .padding(.bottom, Theme.bottomPadding - 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .background(Color.white.opacity(0.96))
                .transition(.opacity)
            }

            if let notice = store.savedNotice {
                StatusNotice(text: notice)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, showTuning ? 300 : 100)
            } else if let error = store.errorMessage, !error.isEmpty {
                StatusNotice(text: error)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, showTuning ? 300 : 100)
            }

            if show3D, let data = line3DData {
                Ink3DView(data: data) { show3D = false }
            }
        }
        .preferredColorScheme(.light)
        .navigationBarHidden(true)
        .animation(Theme.ease, value: showTuning)
        .animation(Theme.ease, value: store.savedNotice)
        .sheet(isPresented: $showInscribe) {
            InscribeView(
                initial: store.quote ?? "",
                onShuffle: { store.randomQuote() },
                onInscribe: { store.inscribe($0) },
                onDecline: { store.declineQuote() }
            )
            .presentationDetents([.height(380)])
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            if store.quote == nil && !store.quoteDeclined { store.changeQuote() }
        }
    }

    private func open3D() {
        guard let result = store.currentResult, result.algorithm == .singleLine,
              let data = Line3DBuilder.build(from: result, lineWidth: store.params.lineWidth)
        else { return }
        line3DData = data
        show3D = true
    }
}
