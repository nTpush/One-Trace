import SwiftUI

struct FinalWorkView: View {
    @EnvironmentObject var store: AppStore
    @State private var showTuning = false
    @State private var showInscribe = false
    @State private var show3D = false
    @State private var showUses = false
    @State private var isPreparing3D = false
    @State private var line3DData: Line3DData?
    let onLeave: () -> Void

    var body: some View {
        ZStack {
            StudioBackdrop()

            VStack(spacing: 0) {
                TopBar(title: PageTitle.finalWork.rawValue, index: "05 / 06",
                       backLabel: "返回", onBack: onLeave)

                PosterStage(image: store.posterImage) {
                    guard !store.isProcessing, !store.isSaving else { return }
                    store.changeQuote()
                }

                VStack(spacing: 10) {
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
                                .padding(.horizontal, 6)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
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
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(QuietPressStyle())
                            .disabled(isPreparing3D || store.isProcessing || store.isSaving)
                            .opacity(isPreparing3D || store.isProcessing || store.isSaving ? 0.45 : 1)
                        }
                    }

                    Button { showUses = true } label: {
                        HStack(spacing: 6) {
                            Text("一根线，能去哪")
                                .font(Theme.quoteFont)
                                .tracking(3)
                                .foregroundColor(Theme.ink)
                            Text("↗")
                                .font(.system(size: 9))
                                .foregroundColor(Theme.muted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(QuietPressStyle())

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
                        QuietTextButton(text: store.savedSignature == nil ? "不存，返回" : "完成", action: onLeave)
                    }
                }
                .padding(.horizontal, Theme.outerMargin)
                .padding(.bottom, Theme.bottomPadding - 4)
                .background(StudioControlBackground())
                .disabled(store.isSaving || store.isProcessing)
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
                .background(Color.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .disabled(store.isSaving || store.isProcessing)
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

            if showUses {
                LineUsesView { showUses = false }
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.light)
        .navigationBarHidden(true)
        .animation(Theme.ease, value: showTuning)
        .animation(Theme.ease, value: showUses)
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
        guard !isPreparing3D, !show3D, !store.isProcessing, !store.isSaving else { return }
        guard let result = store.currentResult, result.algorithm == .singleLine else { return }
        isPreparing3D = true
        defer { isPreparing3D = false }
        guard let data = Line3DBuilder.build(from: result, lineWidth: store.params.lineWidth)
        else { return }
        line3DData = data
        show3D = true
    }
}
