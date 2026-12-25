import SwiftUI

private enum Route: Hashable {
    case select
    case fullLines
    case algorithm
    case finalWork
    case gallery
    case info
    case infoPage(InfoPageKind)
}

@main
struct YihanApp: App {
    @StateObject private var store = AppStore()
    @State private var path = NavigationPath()

    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $path) {
                HomeView(
                    openCreate: { withAnimation(Theme.pageEase) { path.append(Route.select) } },
                    openGallery: { withAnimation(Theme.pageEase) { path.append(Route.gallery) } },
                    openInfo: { withAnimation(Theme.pageEase) { path.append(Route.info) } }
                )
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .select:
                        PhotoSelectView(
                            onConfirm: {
                                guard !store.isProcessing, !store.showFullLoading,
                                      !store.isDetectingFace else { return }
                                Task {
                                    guard await store.generateAll(holdLoading: true) else { return }
                                    // 「成画」静静停一拍，再慢慢揭开下一页
                                    try? await Task.sleep(nanoseconds: 480_000_000)
                                    withAnimation(Theme.pageEase) {
                                        path.append(Route.fullLines)
                                    }
                                    try? await Task.sleep(nanoseconds: 220_000_000)
                                    withAnimation(Theme.revealEase) {
                                        store.showFullLoading = false
                                    }
                                }
                            },
                            onBack: { if !path.isEmpty { path.removeLast() } }
                        )
                    case .fullLines:
                        FullLinesView(
                            onNext: { withAnimation(Theme.pageEase) { path.append(Route.algorithm) } },
                            onBack: { if !path.isEmpty { path.removeLast() } }
                        )
                    case .algorithm:
                        AlgorithmView(
                            onFinish: { withAnimation(Theme.pageEase) { path.append(Route.finalWork) } },
                            onBack: { if !path.isEmpty { path.removeLast() } }
                        )
                    case .finalWork:
                        FinalWorkView {
                            store.clearSession()
                            path = NavigationPath()
                        }
                    case .gallery:
                        GalleryView { path = NavigationPath() }
                    case .info:
                        InfoHubView(
                            onBack: { if !path.isEmpty { path.removeLast() } },
                            openPage: { path.append(Route.infoPage($0)) }
                        )
                    case .infoPage(let kind):
                        InfoDetailView(kind: kind) {
                            if !path.isEmpty { path.removeLast() }
                        }
                    }
                }
            }
            .environmentObject(store)
            .preferredColorScheme(.light)
            .overlay {
                if store.showFullLoading {
                    GenerationLoadingView(stage: store.loadingStage, progress: store.loadingProgress)
                        .transition(.opacity)
                }
            }
        }
    }
}
