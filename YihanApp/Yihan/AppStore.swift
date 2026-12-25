import CoreGraphics
import Foundation
import Photos
import SwiftUI
import UIKit

struct WorkRecord: Codable, Identifiable, Sendable {
    let id: UUID
    let algorithm: AlgorithmKind
    let quote: String?
    let reduction: Double
    let lineWidth: Double
    let hatching: Double
    let assetIdentifier: String?
    let createdAt: Date
    let edition: Int
    var posterLayout: PosterLayout?

    var editionText: String { "1 / \(edition)" }
}

/// 海报直接写入系统相册，App 内不落盘图片文件
enum PhotoSaver {
    /// 统一申请读写权限：一次授权既能存入，也能让作品集读回同一张海报
    static func requestAccess() async throws {
        let granted: Bool
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized, .limited:
            granted = true
        case .notDetermined:
            let next = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            granted = (next == .authorized || next == .limited)
        default:
            granted = false
        }
        guard granted else {
            throw NSError(domain: "Yihan", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "请在设置中允许「一痕」访问相册，才能存入海报"])
        }
    }

    static func save(_ image: UIImage) async throws -> String? {
        try await requestAccess()
        return try await withCheckedThrowingContinuation { continuation in
            var localID: String?
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetChangeRequest.creationRequestForAsset(from: image)
                localID = request.placeholderForCreatedAsset?.localIdentifier
            }) { success, error in
                if success {
                    continuation.resume(returning: localID)
                } else {
                    continuation.resume(throwing: error ?? NSError(
                        domain: "Yihan", code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "存入相册失败"]
                    ))
                }
            }
        }
    }

    static func delete(_ localIdentifier: String?) async throws {
        guard let localIdentifier else { return }
        try await requestAccess()
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil)
        guard let asset = assets.firstObject else { return }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(NSArray(array: [asset]))
            }) { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: error ?? NSError(
                        domain: "Yihan", code: 3,
                        userInfo: [NSLocalizedDescriptionKey: "从相册移除失败"]
                    ))
                }
            }
        }
    }

    static func image(_ localIdentifier: String?) async -> UIImage? {
        guard let localIdentifier, (try? await requestAccess()) != nil else { return nil }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil)
        guard let asset = assets.firstObject else { return nil }

        return await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = false
            var resumed = false

            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: 1200, height: 1698),
                contentMode: .aspectFit,
                options: options
            ) { image, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? NSNumber)?.boolValue ?? false
                let cancelled = (info?[PHImageCancelledKey] as? NSNumber)?.boolValue ?? false
                guard !resumed, !degraded else { return }
                resumed = true
                continuation.resume(returning: cancelled ? nil : image)
            }
        }
    }

}

@MainActor
final class AppStore: ObservableObject {
    @Published var source: UIImage?
    @Published var detectedFace: FaceInfo?
    @Published var loadingStage: String = ""
    @Published var loadingProgress: Double = 0
    @Published var showFullLoading = false
    @Published var fullLinesImage: UIImage?
    @Published var reducedLinesImage: UIImage?
    @Published var results: [AlgorithmKind: PipelineResult] = [:]
    @Published var artworks: [AlgorithmKind: UIImage] = [:]
    @Published var algorithm: AlgorithmKind = .singleLine
    @Published var params = ProcessingParams()
    @Published var quote: String?
    /// 主动选择「不题」：与尚未抽句区分开，回到页面时不再自动补一句
    @Published var quoteDeclined = false
    @Published var posterLayout = PosterLayout()
    @Published var posterImage: UIImage?
    @Published var isProcessing = false
    @Published private(set) var isDetectingFace = false
    @Published var errorMessage: String?
    @Published var works: [WorkRecord] = []
    @Published var savedNotice: String?
    @Published var isSaving = false
    @Published private(set) var savedSignature: String?
    @Published private(set) var galleryImages: [UUID: UIImage] = [:]

    private var loadingImages: Set<UUID> = []

    var currentResult: PipelineResult? { results[algorithm] }
    var currentArtwork: UIImage? { artworks[algorithm] }
    private var nextEdition: Int { (works.map(\.edition).max() ?? 0) + 1 }

    /// 当前海报是否已存入相册；改动题跋、版式或笔法后可以再存一版
    var canSaveCurrent: Bool {
        currentResult != nil && savedSignature != posterSignature
    }

    private var posterSignature: String {
        let layout = posterLayout
        var parts: [String] = [algorithm.rawValue, quote ?? ""]
        parts += [params.reduction, Double(params.lineWidth), params.hatching].map { String($0) }
        parts += [layout.margin, layout.quoteOffset].map { String($0) }
        parts += [String(layout.showLineage), String(layout.showEdition)]
        parts += [source.map { String(ObjectIdentifier($0).hashValue) } ?? ""]
        return parts.joined(separator: "|")
    }

    /// 仅保存作品索引，海报本体全部在系统相册
    private var indexURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("works.json")
    }

    init() {
        loadWorks()
    }

    // MARK: - 选片预览

    func load(_ image: UIImage) {
        source = image
        detectedFace = nil
        savedSignature = nil
        errorMessage = nil
        isDetectingFace = true
        Task {
            defer { isDetectingFace = false }
            guard let cg = image.cgImage else { return }
            detectedFace = try? await LandmarkDetector.detect(in: cg)
        }
    }

    // MARK: - 一次导入，四算法全部生成并保留

    /// holdLoading: 生成成功后先不收起显影层，由调用方控制「成画」停留与揭幕节奏
    @discardableResult
    func generateAll(holdLoading: Bool = false) async -> Bool {
        guard !isProcessing else { return false }
        guard let cg = source?.cgImage else {
            errorMessage = "无法读取照片像素"
            return false
        }
        isProcessing = true
        withAnimation(Theme.ease) { showFullLoading = true }
        loadingStage = "识别"
        loadingProgress = 0.06
        quote = nil
        quoteDeclined = false
        savedSignature = nil
        errorMessage = nil
        // 让 loading 先完成一次渲染，再进入同步密集计算
        try? await Task.sleep(nanoseconds: 140_000_000)
        do {
            var nextResults: [AlgorithmKind: PipelineResult] = [:]
            var nextArtworks: [AlgorithmKind: UIImage] = [:]
            let stages = ["取线", "取舍", "落墨", "落墨"]
            for (idx, kind) in AlgorithmKind.allCases.enumerated() {
                loadingStage = stages[min(idx, stages.count - 1)]
                loadingProgress = 0.06 + Double(idx + 1) / Double(AlgorithmKind.allCases.count) * 0.86
                await Task.yield()
                let r = try await YihanPipeline.run(image: cg, algorithm: kind, params: params)
                nextResults[kind] = r
                nextArtworks[kind] = UIImage(cgImage: Renderer.renderArtwork(result: r, params: params, showFrame: false))
            }
            loadingStage = "成画"
            loadingProgress = 1
            await Task.yield()
            results = nextResults
            artworks = nextArtworks
            if let first = nextResults[.singleLine] {
                let size = CGSize(width: 560, height: 700)
                fullLinesImage = UIImage(cgImage: Renderer.renderContourSheet(
                    contours: first.fullContours,
                    sourceSize: first.imageSize,
                    canvasSize: size,
                    framed: false
                ))
                reducedLinesImage = UIImage(cgImage: Renderer.renderContourSheet(
                    contours: first.reducedContours,
                    sourceSize: first.imageSize,
                    canvasSize: size,
                    framed: false
                ))
            }
            updatePoster()
        } catch {
            errorMessage = error.localizedDescription
            loadingStage = ""
            loadingProgress = 0
            withAnimation(Theme.ease) { showFullLoading = false }
            isProcessing = false
            return false
        }
        if holdLoading {
            loadingStage = "成画"
            loadingProgress = 1
        } else {
            loadingStage = ""
            loadingProgress = 0
            withAnimation(Theme.ease) { showFullLoading = false }
        }
        isProcessing = false
        return true
    }

    /// 调整取舍程度时只重算当前算法
    func regenerateCurrent() async {
        guard !isProcessing else { return }
        guard let cg = source?.cgImage else { return }
        isProcessing = true
        try? await Task.sleep(nanoseconds: 40_000_000)
        do {
            let r = try await YihanPipeline.run(image: cg, algorithm: algorithm, params: params)
            results[algorithm] = r
            artworks[algorithm] = UIImage(cgImage: Renderer.renderArtwork(result: r, params: params, showFrame: false))
            updatePoster()
            if algorithm == .singleLine {
                let size = CGSize(width: 560, height: 700)
                reducedLinesImage = UIImage(cgImage: Renderer.renderContourSheet(
                    contours: r.reducedContours,
                    sourceSize: r.imageSize,
                    canvasSize: size,
                    framed: false
                ))
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isProcessing = false
    }

    /// 重新落笔：不可回头，从头再来；一句话留到最后落定
    @discardableResult
    func recast() async -> Bool {
        await generateAll()
    }

    func selectAlgorithm(_ kind: AlgorithmKind) {
        algorithm = kind
        updatePoster()
    }

    /// 这条线此刻的气质，抽句只从相合的几卷里取
    var quoteMood: QuoteMood {
        QuoteLibrary.mood(for: currentResult, params: params)
    }

    func changeQuote() {
        quote = QuoteLibrary.shared.next(matching: quoteMood)
        quoteDeclined = false
        updatePoster()
    }

    /// 自题面板里的「换一句」：先给一句看，不落纸，由「落上」确认
    func randomQuote() -> String {
        QuoteLibrary.shared.next(matching: quoteMood) ?? ""
    }

    /// 自己题一句；空白等同不题
    func inscribe(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            declineQuote()
            return
        }
        quote = trimmed
        quoteDeclined = false
        updatePoster()
    }

    /// 不题：允许一张没有字的海报
    func declineQuote() {
        quote = nil
        quoteDeclined = true
        updatePoster()
    }

    /// 版面变化时只重排海报，不重跑算法
    func updatePoster() {
        guard let result = currentResult else {
            posterImage = nil
            return
        }
        posterImage = UIImage(cgImage: PosterRenderer.renderImage(
            result: result,
            params: params,
            quote: quote,
            edition: nextEdition,
            layout: posterLayout,
            outputScale: 0.5
        ))
    }

    // MARK: - 保存与作品集

    /// 直接存入系统相册，不落盘文件、不弹分享面板
    func saveCurrent() async {
        guard !isSaving, !isProcessing else { return }
        guard let result = currentResult else {
            errorMessage = "尚无可以存入的作品"
            return
        }
        guard canSaveCurrent else {
            savedNotice = "这张已存入相册"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
                if self?.savedNotice == "这张已存入相册" { self?.savedNotice = nil }
            }
            return
        }
        isSaving = true
        defer { isSaving = false }
        let signature = posterSignature
        let edition = nextEdition
        let poster = UIImage(cgImage: PosterRenderer.renderImage(
            result: result,
            params: params,
            quote: quote,
            edition: edition,
            layout: posterLayout,
            outputScale: 1
        ))
        do {
            let assetID = try await PhotoSaver.save(poster)
            let record = WorkRecord(
                id: UUID(),
                algorithm: algorithm,
                quote: quote,
                reduction: params.reduction,
                lineWidth: Double(params.lineWidth),
                hatching: params.hatching,
                assetIdentifier: assetID,
                createdAt: Date(),
                edition: edition,
                posterLayout: posterLayout
            )
            works.insert(record, at: 0)
            galleryImages[record.id] = posterImage ?? poster
            savedSignature = signature
            persistIndex()
            errorMessage = nil
            savedNotice = "已存入相册"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
                if self?.savedNotice == "已存入相册" { self?.savedNotice = nil }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func image(for work: WorkRecord) -> UIImage? {
        galleryImages[work.id]
    }

    func loadImage(for work: WorkRecord) async {
        guard galleryImages[work.id] == nil, !loadingImages.contains(work.id) else { return }
        loadingImages.insert(work.id)
        let image = await PhotoSaver.image(work.assetIdentifier)
        loadingImages.remove(work.id)
        if let image { galleryImages[work.id] = image }
    }

    /// 从作品集移除，并同步删除相册里那张海报
    func delete(_ work: WorkRecord) async {
        do {
            try await PhotoSaver.delete(work.assetIdentifier)
            works.removeAll { $0.id == work.id }
            galleryImages.removeValue(forKey: work.id)
            persistIndex()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 仅清除 App 内的作品集索引与缓存，不触碰系统相册中的海报
    func clearLocalRecords() {
        works.removeAll()
        galleryImages.removeAll()
        loadingImages.removeAll()
        persistIndex()
    }

    func clearSession() {
        source = nil
        detectedFace = nil
        fullLinesImage = nil
        reducedLinesImage = nil
        results = [:]
        artworks = [:]
        quote = nil
        quoteDeclined = false
        posterImage = nil
        posterLayout = PosterLayout()
        algorithm = .singleLine
        params = ProcessingParams()
        errorMessage = nil
        savedNotice = nil
        isSaving = false
        savedSignature = nil
    }

    private func loadWorks() {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([WorkRecord].self, from: data) else { return }
        // 忽略旧版本以文件形式保存的记录
        works = list.filter { $0.assetIdentifier != nil }
    }

    private func persistIndex() {
        guard let data = try? JSONEncoder().encode(works) else { return }
        try? data.write(to: indexURL)
    }
}
