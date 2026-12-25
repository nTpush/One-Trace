import SwiftUI

/// 自题一句：三十字以内；换一句只是先看看，落上才算数；也允许不题
struct InscribeView: View {
    let onShuffle: () -> String
    let onInscribe: (String) -> Void
    let onDecline: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text: String

    private let limit = 30

    init(
        initial: String,
        onShuffle: @escaping () -> String,
        onInscribe: @escaping (String) -> Void,
        onDecline: @escaping () -> Void
    ) {
        self.onShuffle = onShuffle
        self.onInscribe = onInscribe
        self.onDecline = onDecline
        _text = State(initialValue: initial)
    }

    var body: some View {
        VStack(spacing: 20) {
            HStack(alignment: .center) {
                Text("自题一句")
                    .font(.custom("Songti SC", size: 15))
                    .tracking(4)
                    .foregroundColor(Theme.ink)
                Spacer()
                Text("\(text.count) / \(limit)")
                    .font(Theme.labelFont)
                    .tracking(1)
                    .foregroundColor(Theme.faint)
                Button { dismiss() } label: {
                    Text("取消")
                        .font(.custom("Songti SC", size: 12))
                        .tracking(2)
                        .foregroundColor(Theme.muted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(QuietPressStyle())
            }

            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("不写，也是一种题法。")
                        .font(.custom("Songti SC", size: 15))
                        .tracking(2)
                        .foregroundColor(Theme.faint)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(.custom("Songti SC", size: 15))
                    .lineSpacing(6)
                    .foregroundColor(Theme.ink)
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .onChange(of: text) { _, newValue in
                        if newValue.count > limit {
                            text = String(newValue.prefix(limit))
                        }
                    }
            }
            .frame(height: 104)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .overlay(Rectangle().strokeBorder(Theme.hairline, lineWidth: Theme.hairlineWidth))

            HStack(spacing: 8) {
                QuietButton(text: "换一句", expands: true) {
                    text = onShuffle()
                }
                QuietButton(text: "不题", expands: true) {
                    onDecline()
                    dismiss()
                }
                QuietButton(text: "落上", primary: true, expands: true) {
                    onInscribe(text)
                    dismiss()
                }
            }
        }
        .padding(.horizontal, Theme.outerMargin)
        .padding(.top, 28)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.paper)
    }
}
