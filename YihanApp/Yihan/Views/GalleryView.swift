import SwiftUI

struct GalleryView: View {
    @EnvironmentObject var store: AppStore
    @State private var selected: WorkRecord?
    let onBack: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 18),
        GridItem(.flexible(), spacing: 18)
    ]

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: PageTitle.gallery.rawValue, index: "06 / 06", dark: true,
                   backLabel: "返回", onBack: onBack)

            if store.works.isEmpty {
                Spacer()
                VStack(spacing: 16) {
                    Text("尚无一痕")
                        .font(Theme.pageFont)
                        .tracking(4)
                        .foregroundColor(Theme.wallMuted)
                    Text("存入相册的海报，会在这里归档")
                        .font(Theme.quoteFont)
                        .tracking(2)
                        .foregroundColor(Theme.wallMuted.opacity(0.7))
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 26) {
                        ForEach(store.works) { work in
                            GalleryCard(work: work) {
                                selected = work
                            }
                        }
                    }
                    .padding(.horizontal, Theme.outerMargin)
                    .padding(.top, 14)
                    .padding(.bottom, 36)
                }
            }
        }
        .background(Theme.wall)
        .preferredColorScheme(.dark)
        .navigationBarHidden(true)
        .sheet(item: $selected) { work in
            WorkDetailView(work: work) {
                Task { await store.delete(work) }
                selected = nil
            }
        }
    }
}

private struct GalleryCard: View {
    @EnvironmentObject var store: AppStore
    let work: WorkRecord
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                ZStack {
                    Theme.paper
                    if let image = store.image(for: work) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Text("痕")
                            .font(.custom("Songti SC", size: 18))
                            .foregroundColor(Theme.faint)
                    }
                }
                .aspectRatio(PosterRenderer.width / PosterRenderer.height, contentMode: .fit)
                .shadow(color: Color.black.opacity(0.58), radius: 12, y: 6)

                HStack {
                    Text(work.algorithm.rawValue)
                    Spacer()
                    Text(work.editionText)
                        .opacity(0.7)
                }
                .font(Theme.labelFont)
                .tracking(1)
                .foregroundColor(Theme.wallMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietPressStyle())
        .task { await store.loadImage(for: work) }
    }
}

struct WorkDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false
    let work: WorkRecord
    let onDelete: () -> Void

    var body: some View {
        ZStack {
            StudioBackdrop()

            VStack(spacing: 0) {
                TopBar(title: work.algorithm.rawValue, index: work.editionText,
                       backLabel: "关闭", onBack: { dismiss() })

                PosterStage(image: store.image(for: work))

                HStack(spacing: 12) {
                    Text("已存相册")
                        .font(Theme.quoteFont)
                        .tracking(3)
                        .foregroundColor(Theme.muted)
                    Spacer()
                    QuietTextButton(text: "删除", action: { showDeleteConfirm = true })
                }
                .padding(.horizontal, Theme.outerMargin)
                .padding(.bottom, Theme.bottomPadding - 4)
                .background(StudioControlBackground())
            }
        }
        .preferredColorScheme(.light)
        .navigationBarHidden(true)
        .alert("删除这张海报？", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive, action: onDelete)
        } message: {
            Text("将同时从系统相册中移除，且不可恢复。")
        }
        .task { await store.loadImage(for: work) }
    }
}
