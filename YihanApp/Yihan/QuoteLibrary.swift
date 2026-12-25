import CoreGraphics
import Foundation

/// 画面的气质：只用于抽句，不在界面上给作品贴标签
enum QuoteMood: String, CaseIterable {
    /// 疏：墨少、留白多、寥寥几笔
    case sparse
    /// 密：墨重、排线繁、层叠
    case dense
    /// 明：整体亮、开阔
    case light
    /// 暗：整体沉、内敛
    case dark
}

/// 600 句哲学短句的本地容器：一行一句，纯离线。
/// 文本保持原样：不代写、不署名、不改动；只在抽句时按画面气质选择从哪几卷里取。
final class QuoteLibrary {
    static let shared = QuoteLibrary()

    private(set) var quotes: [String] = []
    private var deck: [Int] = []
    private var deckMood: QuoteMood?
    private var cursor = 0
    private var lastIndex: Int? = nil

    private init() {
        reload()
    }

    func reload() {
        guard let url = Bundle.main.url(forResource: "quotes", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            quotes = []
            resetDeck(for: nil)
            return
        }
        quotes = text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        resetDeck(for: nil)
    }

    // MARK: - 气质与卷目的对应

    /// 原句共十二卷，每卷五十则。按卷的主题归入四种气质，每池三卷：
    /// 疏 ← 存在与虚无 / 语言与沉默 / 美与留白
    /// 密 ← 时间与记忆 / 知识与真理 / 世界与秩序
    /// 明 ← 意识与感受 / 自由与命运 / 他人与爱
    /// 暗 ← 自我与身份 / 伦理与边界 / 死亡与有限
    private func pool(for mood: QuoteMood?) -> [Int] {
        guard let mood else { return Array(quotes.indices) }
        let volumes: [Int]
        switch mood {
        case .sparse: volumes = [0, 5, 8]
        case .dense: volumes = [1, 4, 11]
        case .light: volumes = [3, 6, 9]
        case .dark: volumes = [2, 7, 10]
        }
        let perVolume = 50
        var indices: [Int] = []
        for volume in volumes {
            let start = volume * perVolume
            guard start < quotes.count else { continue }
            indices.append(contentsOf: start..<min(start + perVolume, quotes.count))
        }
        return indices.isEmpty ? Array(quotes.indices) : indices
    }

    private func resetDeck(for mood: QuoteMood?) {
        deck = pool(for: mood)
        // Fisher–Yates 洗牌，一轮不重复
        for i in stride(from: deck.count - 1, through: 1, by: -1) {
            let j = Int.random(in: 0...i)
            deck.swapAt(i, j)
        }
        deckMood = mood
        cursor = 0
    }

    /// 抽出一句；同一气质内一轮不重复，相邻两次不重复
    func next(matching mood: QuoteMood? = nil) -> String? {
        guard !quotes.isEmpty else { return nil }
        if mood != deckMood || cursor >= deck.count {
            resetDeck(for: mood)
        }
        var pick = deck[cursor]
        if pick == lastIndex && deck.count > 1 {
            cursor += 1
            if cursor >= deck.count { resetDeck(for: mood) }
            pick = deck[min(cursor, deck.count - 1)]
        }
        cursor += 1
        lastIndex = pick
        return quotes[pick]
    }

    // MARK: - 从这条线读气质

    /// 疏密看落在纸上的线，不看原照片的黑：照片里的暗部并不是墨。
    /// 以落墨笔画总长相对画幅对角线的负载为据；中度留白时再按灰度分明暗。
    static func mood(for result: PipelineResult?, params: ProcessingParams) -> QuoteMood {
        guard let result else { return .sparse }
        let diag = max(1, (result.imageSize.width * result.imageSize.width
            + result.imageSize.height * result.imageSize.height).squareRoot())
        var length: CGFloat = 0
        for seg in result.segments where seg.points.count >= 2 {
            for j in 1..<seg.points.count {
                let a = seg.points[j - 1], b = seg.points[j]
                length += ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
            }
        }
        for (a, b, _) in result.hatchLines {
            length += ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
        }
        let load = length / diag
        let facets = result.triangles.count

        if load <= 8 && facets < 120 { return .sparse }
        if load >= 12 || facets >= 180 { return .dense }

        // 中度留白：这一句跟着纸的明暗走
        guard !result.grayscale.isEmpty else { return .sparse }
        var sum = 0
        var samples = 0
        var i = 0
        while i < result.grayscale.count {
            sum += Int(result.grayscale[i])
            samples += 1
            i += 16
        }
        let mean = Double(sum) / Double(max(1, samples)) / 255.0
        if mean > 0.66 { return .light }
        if mean < 0.42 { return .dark }
        return load > 10 ? .dense : .sparse
    }
}
