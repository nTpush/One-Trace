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
                    openCreate: { path.append(Route.select) },
                    openGallery: { path.append(Route.gallery) },
                    openInfo: { path.append(Route.info) }
                )
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .select:
                        PhotoSelectView(
                            onConfirm: {
                                Task {
                                    await store.generateAll()
                                    path.append(Route.fullLines)
                                }
                            },
                            onBack: { if !path.isEmpty { path.removeLast() } }
                        )
                    case .fullLines:
                        FullLinesView(
                            onNext: { path.append(Route.algorithm) },
                            onBack: { if !path.isEmpty { path.removeLast() } }
                        )
                    case .algorithm:
                        AlgorithmView(
                            onFinish: { path.append(Route.finalWork) },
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
            .animation(Theme.ease, value: store.showFullLoading)
        }
    }
}
