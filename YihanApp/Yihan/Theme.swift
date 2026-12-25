import SwiftUI

/// 黑白高级极简：只留黑、白与少量中性灰
enum Theme {
    static let ink = Color.black
    static let paper = Color.white
    static let muted = Color(white: 0.46)
    static let faint = Color(white: 0.78)
    static let hairline = Color(white: 0.86)

    /// 展墙深灰：承托白色 A4 海报，令纸边与比例可见
    static let wall = Color(white: 0.11)
    static let wallMuted = Color(white: 0.48)
    static let wallHairline = Color(white: 0.28)

    static let titleFont = Font.custom("Songti SC", size: 44).weight(.regular)
    static let pageFont = Font.custom("Songti SC", size: 24).weight(.regular)
    static let quoteFont = Font.custom("Songti SC", size: 12).weight(.regular)
    static let bodyFont = Font.system(size: 13, weight: .regular, design: .default)
    static let labelFont = Font.system(size: 11, weight: .regular, design: .default)

    static let outerMargin: CGFloat = 24
    static let frameLine: CGFloat = 1
    static let hairlineWidth: CGFloat = 0.5
    static let stageMaxWidth: CGFloat = 330
    static let stageAspectRatio: CGFloat = 1.28
    static let bottomPadding: CGFloat = 28

    /// 慢、匀、无回弹
    static let ease = Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.35)
    /// 页面之间的推进：舒缓、不弹跳
    static let pageEase = Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 0.55)
    /// 落笔完成后缓缓揭开下一页
    static let revealEase = Animation.timingCurve(0.22, 0.08, 0.22, 1, duration: 0.8)
}

enum PageTitle: String {
    case home = "一痕"
    case select = "选择照片"
    case fullLines = "原始轮廓"
    case algorithm = "取舍与落墨"
    case finalWork = "成画"
    case gallery = "作品集"
}
