import PhotosUI
import SwiftUI

struct PhotoSelectView: View {
    @EnvironmentObject var store: AppStore
    @State private var pickerItem: PhotosPickerItem?
    let onConfirm: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: PageTitle.select.rawValue, index: "02 / 06",
                   backLabel: "返回", onBack: onBack)

            StageCanvas { size in
                ZStack {
                    Theme.paper

                    if let source = store.source {
                        Image(uiImage: source)
                            .resizable()
                            .scaledToFit()

                        if let face = store.detectedFace {
                            FaceDetectionOverlay(face: face, imageSize: pixelSize(of: source))
                                .frame(width: size.width, height: size.height)
                                .allowsHitTesting(false)
                        }
                    } else {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            VStack(spacing: 14) {
                                Rectangle()
                                    .fill(Color.black)
                                    .frame(width: 22, height: 0.7)
                                Text("选择照片")
                                    .font(Theme.pageFont)
                                    .tracking(4)
                                    .foregroundColor(.black)
                                Text("一张正面人像即可")
                                    .font(Theme.quoteFont)
                                    .tracking(2)
                                    .foregroundColor(Theme.muted)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(QuietPressStyle())
                    }
                }
                .frame(width: size.width, height: size.height)
            }

            PageCaption(text: caption)

            HStack(spacing: 12) {
                if store.source != nil {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Text("重选")
                            .font(.custom("Songti SC", size: 13))
                            .tracking(1.5)
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .overlay(Rectangle().strokeBorder(Color.black, lineWidth: Theme.hairlineWidth))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(QuietPressStyle())

                    QuietButton(text: "确认", primary: true, expands: true, action: onConfirm)
                        .disabled(!canConfirm)
                        .opacity(canConfirm ? 1 : 0.45)
                } else {
                    QuietButton(text: "示例人像", expands: true, action: loadSample)
                }
            }
            .padding(.horizontal, Theme.outerMargin)
            .padding(.bottom, Theme.bottomPadding)
        }
        .background(Theme.paper)
        .navigationBarHidden(true)
        .onAppear {
            if store.source == nil { loadSample() }
        }
        .onChange(of: pickerItem) { _, item in
            Task {
                guard let item,
                      let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { return }
                store.load(image)
            }
        }
    }

    private var canConfirm: Bool {
        !store.isDetectingFace && !store.isProcessing && !store.showFullLoading
    }

    private var caption: String {
        if let face = store.detectedFace {
            return "已识别 · \(face.pointCount) 点"
        }
        return store.source == nil ? "照片只在本机处理" : "识别中"
    }

    private func pixelSize(of image: UIImage) -> CGSize {
        guard let cg = image.cgImage else { return image.size }
        return CGSize(width: cg.width, height: cg.height)
    }

    private func loadSample() {
        guard let url = Bundle.main.url(forResource: "sample", withExtension: "jpg"),
              let data = try? Data(contentsOf: url),
              let image = UIImage(data: data) else { return }
        store.load(image)
    }
}
