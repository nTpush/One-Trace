import SwiftUI

/// 上架所需的基础信息页：隐私政策、使用条款、关于、帮助与反馈
enum InfoPageKind: String, Hashable {
    case privacy
    case terms
    case about
    case support

    var title: String {
        switch self {
        case .privacy: return "隐私政策"
        case .terms: return "使用条款"
        case .about: return "关于一痕"
        case .support: return "帮助与反馈"
        }
    }

    var englishTitle: String {
        switch self {
        case .privacy: return "Privacy Policy"
        case .terms: return "Terms of Use"
        case .about: return "About One Trace"
        case .support: return "Help & Feedback"
        }
    }

    var subtitle: String {
        switch self {
        case .privacy: return "离线运行 · 数据处理与相册权限"
        case .terms: return "使用范围 · 肖像与生成结果"
        case .about: return "立意 · 功能与版本"
        case .support: return "常见问题 · 反馈方式"
        }
    }

    var englishSubtitle: String {
        switch self {
        case .privacy: return "Offline by design · data & photo access"
        case .terms: return "Scope · portraits & generated results"
        case .about: return "Intent · features & version"
        case .support: return "FAQ · how to reach us"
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
                    Text("一根线、一句话、一次被看见")
                        .font(Theme.quoteFont)
                        .tracking(2)
                        .foregroundColor(Theme.muted)
                        .padding(.top, 18)

                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 0.5)
                        .padding(.vertical, 26)

                    Text("不联网 · 不存原图 · 不设账号")
                        .font(Theme.labelFont)
                        .tracking(2)
                        .foregroundColor(Theme.muted)
                        .padding(.bottom, 24)

                    ForEach([InfoPageKind.privacy, .terms, .about, .support], id: \.self) { kind in
                        Button { openPage(kind) } label: {
                            VStack(alignment: .leading, spacing: 5) {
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
                                Text(kind.subtitle)
                                    .font(Theme.labelFont)
                                    .tracking(1)
                                    .foregroundColor(Theme.muted)
                            }
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(QuietPressStyle())

                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(height: 0.5)
                    }

                    Button { UIApplication.shared.open(repositoryURL) } label: {
                        HStack {
                            Text("源码")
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
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(QuietPressStyle())
                    }

                    Spacer(minLength: 36)

                    Text("版本 1.0 (1) · 纯离线 · 仅支持 iPhone · iOS 18 以上")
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

    private let issuesURL = URL(string: "https://github.com/nTpush/One-Trace/issues")!
    private let repositoryURL = URL(string: "https://github.com/nTpush/One-Trace")!

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: language == .zh ? kind.title : kind.englishTitle,
                   index: nil, backLabel: language == .zh ? "返回" : "Back", onBack: onBack)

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
                    } else if kind == .support {
                        supportContent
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

    // MARK: - 关于一痕

    @ViewBuilder
    private var aboutContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(language == .zh ? "一根线、一句话、一次被看见" : "One line. One sentence. To have been seen.")
                .font(Theme.quoteFont)
                .tracking(2)
                .foregroundColor(Theme.ink)

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 0.5)

            paragraph(language == .zh
                ? "把一个人减到只剩一根线，用最少的痕迹，确认「我曾这样被看见过」。"
                : "Reduce a person to a single line, and with the least possible trace, affirm: I was seen, just like this.")

            paragraph(language == .zh
                ? "一痕（One Trace）在本地识别人像轮廓，经取舍与连笔，落在一张 A4 纸上。单线勾勒还可立起来，在展台上缓缓环绕；其余笔法只提供纸本海报。"
                : "One Trace detects portrait contours on your device, reduces and joins them into one continuous line, and places it on an A4 sheet. The single-line work can also stand upright and turn slowly on a plinth; other methods remain on paper.")

            paragraph(language == .zh
                ? "线不必画完。你可以换一句题跋，调一次笔法，也可以选择不存。"
                : "The line need not be finished. You may change the inscription, adjust the stroke, or choose not to keep it at all.")

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 0.5)

            paragraph(language == .zh
                ? "版本 1.0 (1) · 纯离线 · 仅支持 iPhone（iOS 18 以上）"
                : "Version 1.0 (1) · Fully offline · iPhone only (iOS 18 or later)")

            linkRow(language == .zh ? "问题与反馈 · GitHub Issues" : "Support & feedback · GitHub Issues",
                    url: issuesURL)
        }
        .padding(.top, 12)
    }

    // MARK: - 帮助与反馈

    @ViewBuilder
    private var supportContent: some View {
        let faqs: [(String, String)] = language == .zh ? zhFAQ : enFAQ
        VStack(alignment: .leading, spacing: 20) {
            Text(language == .zh ? "常见问题" : "Frequently asked questions")
                .font(Theme.quoteFont)
                .tracking(2)
                .foregroundColor(Theme.ink)

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 0.5)

            ForEach(Array(faqs.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 7) {
                    Text(item.0)
                        .font(Theme.quoteFont)
                        .tracking(1)
                        .foregroundColor(Theme.ink)
                    paragraph(item.1)
                }
            }

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 0.5)

            linkRow(language == .zh ? "问题与反馈 · GitHub Issues" : "Support & feedback · GitHub Issues",
                    url: issuesURL)
            linkRow(language == .zh ? "查看源码 · GitHub" : "Source code · GitHub",
                    url: repositoryURL)

            paragraph(language == .zh
                ? "版本 1.0 (1) · 提交反馈时请附上设备型号与系统版本；一痕不上传日志或任何个人信息。"
                : "Version 1.0 (1) · When reporting an issue, please include your device model and iOS version. One Trace never uploads logs or personal information.")
        }
        .padding(.top, 12)
    }

    // MARK: - 隐私政策与使用条款

    @ViewBuilder
    private var documentContent: some View {
        let sections: [(String, String)] = language == .zh ? zhSections : enSections
        VStack(alignment: .leading, spacing: 20) {
            Text(language == .zh ? "生效日期：2026 年 12 月 25 日 · 版本 1.0 (1)"
                                 : "Effective date: December 25, 2026 · Version 1.0 (1)")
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
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 0.5)
                linkRow(language == .zh ? "联系方式 · GitHub Issues" : "Contact · GitHub Issues",
                        url: issuesURL)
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

    private func linkRow(_ title: String, url: URL) -> some View {
        Button { openURL(url) } label: {
            HStack {
                Text(title)
                    .font(Theme.quoteFont)
                    .tracking(1)
                    .foregroundColor(Theme.ink)
                    .underline()
                Spacer()
                Text("↗")
                    .font(Theme.labelFont)
                    .foregroundColor(Theme.muted)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietPressStyle())
    }

    private var zhSections: [(String, String)] {
        switch kind {
        case .privacy:
            return [
                ("一、完全离线", "一痕（One Trace）全部在设备本地运行，不连接互联网，没有服务器，也不集成任何第三方 SDK、广告、分析或崩溃上报组件。识别、轮廓计算、海报渲染与立体展示均在本机完成。"),
                ("二、照片处理", "你通过系统照片选择器选取的人像，仅在设备内存中用于 Apple Vision 关键点检测与本地轮廓计算。一痕只读取你主动选中的这一张照片；原图不会上传，也不会写入 App 存储，处理结束后即释放。App 内置一张示例人像供体验。"),
                ("三、相册权限", "仅在你主动点击「存入相册」时，生成的 A4 海报才会写入系统相册；作品集依据该海报的相册本地标识符读回缩略图与详情，且禁用网络访问。App 不会读取、修改或删除相册中的其他照片。在作品集详情中删除海报，会同步从系统相册移除，且不可恢复。"),
                ("四、本地记录", "App 仅在文档目录保存一份作品集索引（works.json），记录每条作品的编号、算法、题跋、笔法与版式参数、版号、创建时间，以及对应相册海报的本地标识符。原图与海报图片文件不保存在 App 内，也不跨设备同步。你可以在「关于与隐私」中清除本地作品记录，或卸载 App 以彻底移除全部本地数据。"),
                ("五、账号与儿童数据", "本 App 无需注册，不要求姓名、邮箱或任何个人身份信息，也不定向收集儿童数据。"),
                ("六、权限管理与数据删除", "可随时在 iPhone「设置 → 隐私与安全性 → 照片」中调整一痕的相册权限。「清除本地作品记录」只移除 App 内索引，不删除系统相册中的海报；如需删除海报本体，请在作品集详情中删除，或在系统相册中手动删除。"),
                ("七、政策更新与联系", "若隐私政策随版本调整，更新内容会在此页及项目仓库的 PRIVACY.md 中体现。问题与反馈：GitHub Issues。")
            ]
        case .terms:
            return [
                ("一、使用范围", "一痕仅供个人创作与欣赏。由你生成的海报归你所有，可自由使用，但不得用于违法用途或侵害他人合法权益。"),
                ("二、肖像与素材责任", "你应确保所导入的人像照片已取得合法使用许可，尤其是涉及他人肖像时。"),
                ("三、生成结果", "算法结果受照片光线、角度与面部特征影响，可能不完全符合预期，按「现状」提供，不对其特定用途的适用性作担保。立体观看中的背面结构为依据正面线条作出的艺术推演，并非真人三维扫描。"),
                ("四、题跋内容", "内置题跋仅供个人表达参考；自题内容由你自行创作并负责，仅随海报在本地渲染，不上传至任何服务器。"),
                ("五、费用与服务", "本 App 无内购、无订阅、无广告，亦不提供云端存储或账号服务。"),
                ("六、条款变更", "条款可能随版本更新，继续使用该 App 即视为接受更新后的条款。")
            ]
        case .about, .support:
            return []
        }
    }

    private var enSections: [(String, String)] {
        switch kind {
        case .privacy:
            return [
                ("1. Fully offline", "One Trace runs entirely on your device. It never connects to the internet, has no server, and includes no third-party SDKs, ads, analytics, or crash reporting. Detection, contour computation, poster rendering, and the 3D presentation all happen locally."),
                ("2. Photo processing", "The portrait you pick through the system photo picker is held in memory only for on-device Apple Vision landmark detection and local contour extraction. One Trace reads only the single image you select. The original photo is never uploaded or written to app storage, and is released once processing finishes. One sample portrait is bundled for demonstration."),
                ("3. Photo Library access", "Only when you tap \"Save to Photos\" is the generated A4 poster written to your Photo Library. The gallery reads back those posters using their local asset identifiers, with network access disabled. The app never reads, edits, or deletes any other photos. Deleting a poster in the gallery also removes that poster from your Photo Library, irreversibly."),
                ("4. Local records", "The app stores only a gallery index (works.json) in its documents directory, containing each work's ID, algorithm, inscription, stroke and layout parameters, edition, creation date, and the local identifier of the corresponding Photo Library asset. Original photos and poster image files are not stored inside the app and are never synced across devices. You can clear local records in About & Privacy, or delete the app to remove all local data."),
                ("5. Accounts and children's data", "No account is required. The app does not ask for your name, email, or any personal identity information, and does not knowingly collect data from children."),
                ("6. Managing permissions and data", "You can change One Trace's photo access at any time in iPhone Settings → Privacy & Security → Photos. \"Clear local records\" removes only the in-app index and leaves posters in your Photo Library intact; to delete a poster itself, remove it in the gallery detail view or in the Photos app."),
                ("7. Updates and contact", "Any changes to this policy will appear here and in PRIVACY.md in the project repository. Support and feedback: GitHub Issues.")
            ]
        case .terms:
            return [
                ("1. Scope of use", "One Trace is provided for personal creation and appreciation. You own the posters you generate and may use them freely, provided they are not used for unlawful purposes or in violation of others' rights."),
                ("2. Source material", "You are responsible for having the right to use any portrait you import, particularly when it depicts another person."),
                ("3. Generated results", "Results depend on lighting, angle, and facial features and are provided \"as is\", without warranty of fitness for any particular purpose. The reverse side shown in the 3D presentation is an artistic extrapolation from the front line drawing, not a 3D scan of a real person."),
                ("4. Inscriptions", "Built-in inscriptions are offered as prompts for personal expression. Any inscription you write yourself is your own responsibility, is rendered locally with the poster, and is never transmitted to a server."),
                ("5. Fees and services", "This app has no in-app purchases, subscriptions, or advertisements, and offers no cloud storage or account services."),
                ("6. Changes", "These terms may be updated with future versions; continued use of the app constitutes acceptance of the updated terms.")
            ]
        case .about, .support:
            return []
        }
    }

    private var zhFAQ: [(String, String)] {
        [
            ("照片会被上传吗？", "不会。一痕完全离线，没有服务器与联网代码；照片只在设备内存中处理，结束后即释放。"),
            ("为什么需要相册权限？", "仅在你主动点击「存入相册」时写入生成的 A4 海报，并在作品集中读回这些海报；不会读取或修改其他照片。"),
            ("如何删除已存的海报？", "进入「作品集」，点开对应海报，点「删除」；该海报会同时从系统相册中移除，且不可恢复。"),
            ("如何清除本地记录？", "在「关于与隐私」中点「清除本地作品记录」，只清除 App 内索引；系统相册中的海报需另行删除，或卸载 App 一并移除本地数据。"),
            ("为什么只有单线勾勒能立体观看？", "立体观看是「单线勾勒」专属的空间展示，让同一根线在展台上缓缓环绕；其余笔法仅提供 A4 海报。"),
            ("识别不到人脸怎么办？", "换用光线均匀、正面、五官无遮挡的人像，或先以「示例人像」体验完整流程。")
        ]
    }

    private var enFAQ: [(String, String)] {
        [
            ("Is my photo uploaded?", "Never. One Trace is fully offline with no server or networking code. Photos are processed in device memory and released afterward."),
            ("Why does the app need Photo Library access?", "Only to write the A4 poster when you tap \"Save to Photos\", and to read those posters back in the gallery. Other photos are never read or modified."),
            ("How do I delete a saved poster?", "Open Gallery, tap the poster, then tap Delete. The poster is also removed from your Photo Library and cannot be recovered."),
            ("How do I clear local records?", "In About & Privacy, tap \"Clear local records\" to remove only the in-app index. Posters in your Photo Library must be deleted separately, or remove all local data by deleting the app."),
            ("Why is 3D viewing available only for Single Line?", "3D viewing is a spatial presentation exclusive to Single Line, turning the very same line on a plinth. Other methods produce A4 posters only."),
            ("What if no face is detected?", "Try a well-lit, front-facing portrait with an unobstructed face, or use the bundled sample portrait to try the full flow.")
        ]
    }
}
