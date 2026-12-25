import SwiftUI

/// 上架所需的基础信息页：隐私政策、使用条款、关于
enum InfoPageKind: String, Hashable {
    case privacy
    case terms
    case about

    var title: String {
        switch self {
        case .privacy: return "隐私政策"
        case .terms: return "使用条款"
        case .about: return "关于一痕"
        }
    }

    var englishTitle: String {
        switch self {
        case .privacy: return "Privacy Policy"
        case .terms: return "Terms of Use"
        case .about: return "About"
        }
    }
}

private enum InfoLanguage: String {
    case zh
    case en
}

struct InfoHubView: View {
    @EnvironmentObject var store: AppStore
    @State private var showClearConfirm = false
    let onBack: () -> Void
    let openPage: (InfoPageKind) -> Void

    private let repositoryURL = URL(string: "https://github.com/nTpush/One-Trace")!

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: "关于与隐私", index: nil, backLabel: "返回", onBack: onBack)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("一痕")
                        .font(Theme.pageFont)
                        .tracking(6)
                        .foregroundColor(Theme.ink)
                    Text("ONE TRACE")
                        .font(.system(size: 10, weight: .regular))
                        .tracking(3)
                        .foregroundColor(Theme.muted)
                        .padding(.top, 6)

                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 0.5)
                        .padding(.vertical, 30)

                    ForEach([InfoPageKind.privacy, .terms, .about], id: \.self) { kind in
                        Button { openPage(kind) } label: {
                            HStack {
                                Text(kind.title)
                                    .font(Theme.quoteFont)
                                    .tracking(2)
                                    .foregroundColor(Theme.ink)
                                Spacer()
                                Text("›")
                                    .font(.system(size: 16))
                                    .foregroundColor(Theme.faint)
                            }
                            .padding(.vertical, 16)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(QuietPressStyle())

                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(height: 0.5)
                    }

                    Button { UIApplication.shared.open(repositoryURL) } label: {
                        HStack {
                            Text("源码与反馈")
                                .font(Theme.quoteFont)
                                .tracking(2)
                                .foregroundColor(Theme.ink)
                            Spacer()
                            Text("GitHub")
                                .font(Theme.labelFont)
                                .tracking(1)
                                .foregroundColor(Theme.muted)
                        }
                        .padding(.vertical, 16)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(QuietPressStyle())

                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 0.5)

                    if !store.works.isEmpty {
                        Button { showClearConfirm = true } label: {
                            Text("清除本地作品记录")
                                .font(Theme.labelFont)
                                .tracking(2)
                                .foregroundColor(Theme.muted)
                                .padding(.vertical, 20)
                        }
                        .buttonStyle(QuietPressStyle())
                    }

                    Spacer(minLength: 36)

                    Text("版本 1.0 (1) · 纯离线 · iPhone")
                        .font(Theme.labelFont)
                        .tracking(1)
                        .foregroundColor(Theme.faint)
                        .padding(.bottom, Theme.bottomPadding)
                }
                .padding(.horizontal, Theme.outerMargin)
                .padding(.top, 18)
            }
        }
        .background(Theme.paper)
        .navigationBarHidden(true)
        .alert("清除本地作品记录？", isPresented: $showClearConfirm) {
            Button("取消", role: .cancel) {}
            Button("清除", role: .destructive) { store.clearLocalRecords() }
        } message: {
            Text("仅清除本 App 内的作品集索引，不会删除系统相册中的海报。")
        }
    }
}

struct InfoDetailView: View {
    @Environment(\.openURL) private var openURL
    @State private var language: InfoLanguage = .zh
    let kind: InfoPageKind
    let onBack: () -> Void

    private let repositoryURL = URL(string: "https://github.com/nTpush/One-Trace/issues")!

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: language == .zh ? kind.title : kind.englishTitle,
                   index: nil, backLabel: "返回", onBack: onBack)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Spacer()
                        Button { language = language == .zh ? .en : .zh } label: {
                            Text(language == .zh ? "EN" : "中文")
                                .font(Theme.labelFont)
                                .tracking(1)
                                .foregroundColor(Theme.muted)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(QuietPressStyle())
                    }

                    if kind == .about {
                        aboutContent
                    } else {
                        documentContent
                    }
                }
                .padding(.horizontal, Theme.outerMargin)
                .padding(.top, 8)
                .padding(.bottom, Theme.bottomPadding)
            }
        }
        .background(Theme.paper)
        .navigationBarHidden(true)
    }

    @ViewBuilder
    private var aboutContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(language == .zh ? "一根线、一句话、留下一个人" : "One line. One sentence. One person kept.")
                .font(Theme.quoteFont)
                .tracking(2)
                .foregroundColor(Theme.ink)

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 0.5)

            paragraph(language == .zh
                ? "一痕（One Trace）把一张人像收成一笔连续的线，再落在一张 A4 纸上。所有计算都在你的设备上完成，不联网、不保存原图、不留下账号。"
                : "One Trace turns a portrait into one continuous line and places it on an A4 sheet. Every computation happens on your device — no network, no saved originals, no account.")

            paragraph(language == .zh
                ? "线不必画完。你可以换一句题跋，调一次笔法，也可以选择不留。"
                : "The line need not be finished. You may change the inscription, adjust the stroke, or choose not to keep it at all.")

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 0.5)

            paragraph(language == .zh ? "版本 1.0 (1) · 仅支持 iPhone" : "Version 1.0 (1) · iPhone only")

            Button { openURL(repositoryURL) } label: {
                Text(language == .zh ? "问题与反馈 · GitHub Issues" : "Support & feedback · GitHub Issues")
                    .font(Theme.quoteFont)
                    .tracking(1)
                    .foregroundColor(Theme.ink)
                    .underline()
                    .padding(.vertical, 8)
            }
            .buttonStyle(QuietPressStyle())
        }
        .padding(.top, 12)
    }

    @ViewBuilder
    private var documentContent: some View {
        let sections: [(String, String)] = language == .zh ? zhSections : enSections
        VStack(alignment: .leading, spacing: 20) {
            Text(language == .zh ? "生效日期：2026 年 12 月 25 日" : "Effective date: December 25, 2026")
                .font(Theme.labelFont)
                .tracking(1)
                .foregroundColor(Theme.muted)

            ForEach(Array(sections.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 7) {
                    Text(item.0)
                        .font(Theme.quoteFont)
                        .tracking(1)
                        .foregroundColor(Theme.ink)
                    paragraph(item.1)
                }
            }

            if kind == .privacy {
                Button { openURL(repositoryURL) } label: {
                    Text(language == .zh ? "联系方式 · GitHub Issues" : "Contact · GitHub Issues")
                        .font(Theme.quoteFont)
                        .tracking(1)
                        .foregroundColor(Theme.ink)
                        .underline()
                        .padding(.top, 8)
                }
                .buttonStyle(QuietPressStyle())
            }
        }
        .padding(.top, 12)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(Theme.bodyFont)
            .foregroundColor(Theme.muted)
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var zhSections: [(String, String)] {
        switch kind {
        case .privacy:
            return [
                ("一、完全离线", "一痕（One Trace）全部在设备本地运行，不连接互联网，没有服务器，也不集成任何第三方 SDK、广告、分析或崩溃上报组件。"),
                ("二、照片处理", "你选取的人像照片只在设备内存中用于 Apple Vision 关键点检测与本地轮廓计算。原图不会上传，也不会写入 App 存储，处理结束后即释放。"),
                ("三、相册权限", "仅在你主动点击「存入相册」时，生成的 A4 海报才会写入系统相册；作品集需要读取这些海报以显示缩略图与详情。App 不会读取、修改或删除相册中的其他照片。在作品集详情中删除海报时，会同步从系统相册移除该张海报。"),
                ("四、本地记录", "作品集索引、版式与题跋偏好仅保存在设备本地，不跨设备同步。你可以在「关于与隐私」中清除本地作品记录，或卸载 App 以彻底移除全部本地数据。"),
                ("五、账号与儿童数据", "本 App 无需注册，不要求姓名、邮箱或任何个人身份信息，也不定向收集儿童数据。"),
                ("六、政策更新", "若隐私政策随版本调整，更新内容会在此页及版本说明中体现。")
            ]
        case .terms:
            return [
                ("一、使用范围", "一痕仅供个人创作与欣赏。由你生成的海报归你所有，可自由使用，但不得用于违法用途或侵害他人合法权益。"),
                ("二、素材责任", "你应确保所导入的人像照片已取得合法使用许可，尤其是涉及他人肖像时。"),
                ("三、生成结果", "算法结果受照片光线、角度与面部特征影响，可能不完全符合预期，按「现状」提供，不对其特定用途的适用性作担保。"),
                ("四、费用与广告", "本 App 无内购、无订阅、无广告，亦不提供云端存储或账号服务。"),
                ("五、条款变更", "条款可能随版本更新，继续使用该 App 即视为接受更新后的条款。")
            ]
        case .about:
            return []
        }
    }

    private var enSections: [(String, String)] {
        switch kind {
        case .privacy:
            return [
                ("1. Fully offline", "One Trace runs entirely on your device. It never connects to the internet, has no server, and includes no third-party SDKs, ads, analytics, or crash reporting."),
                ("2. Photo processing", "The portrait you choose is held in memory only for Apple Vision landmark detection and local contour extraction. The original photo is never uploaded or written to app storage, and is released once processing finishes."),
                ("3. Photo Library access", "Only when you tap \"Save to Photos\" is the generated A4 poster written to your Photo Library. The gallery reads back those posters to display thumbnails and details. The app never reads, edits, or deletes any other photos. Deleting a poster in the gallery also removes that poster from your Photo Library."),
                ("4. Local records", "The gallery index, layout settings, and inscription preferences stay on your device and are never synced. You can clear local records in About & Privacy, or delete the app to remove all local data."),
                ("5. Accounts and children's data", "No account is required. The app does not ask for your name, email, or any personal identity information, and does not knowingly collect data from children."),
                ("6. Updates", "Any changes to this policy will appear here and in the release notes.")
            ]
        case .terms:
            return [
                ("1. Scope of use", "One Trace is provided for personal creation and appreciation. You own the posters you generate and may use them freely, provided they are not used for unlawful purposes or in violation of others' rights."),
                ("2. Source material", "You are responsible for having the right to use any portrait you import, particularly when it depicts another person."),
                ("3. Generated results", "Results depend on lighting, angle, and facial features and are provided \"as is\", without warranty of fitness for any particular purpose."),
                ("4. Fees and ads", "This app has no in-app purchases, subscriptions, or advertisements, and offers no cloud storage or account services."),
                ("5. Changes", "These terms may be updated with future versions; continued use constitutes acceptance of the updated terms.")
            ]
        case .about:
            return []
        }
    }
}
