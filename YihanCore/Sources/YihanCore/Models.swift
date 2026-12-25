import CoreGraphics
import Foundation

/// 带语义分区的人脸关键点
public struct Landmark: Sendable {
    public let index: Int
    public let region: String
    public let regionIndex: Int
    public let point: CGPoint
    public let label: String
}

public struct FaceInfo: Sendable {
    public let boundingBox: CGRect
    public let roll: Double?
    public let yaw: Double?
    public let pitch: Double?
    public let revision: Int
    public let landmarks: [Landmark]

    public var pointCount: Int { landmarks.count }
}

/// 一条轮廓及其显著度（0..1）
public struct Contour: Sendable {
    public var points: [CGPoint]
    public var significance: Double

    public var endpoints: (CGPoint, CGPoint)? {
        guard points.count >= 2 else { return nil }
        return (points.first!, points.last!)
    }
}

/// 变宽墨迹笔画
public struct InkSegment: Sendable {
    public var points: [CGPoint]
    public var widths: [CGFloat]
    public var opacity: CGFloat
    public var isBridge: Bool
}

public enum AlgorithmKind: String, CaseIterable, Codable, Sendable {
    case singleLine = "单线勾勒"
    case topology   = "点线拓扑"
    case hatching   = "钢笔排线"
    case facets     = "几何切面"
}

public struct ProcessingParams: Sendable {
    /// 删减程度 0..1，越大线条越少
    public var reduction: Double = 0.72
    /// 基础线宽（pt）
    public var lineWidth: CGFloat = 1.15
    /// 排线强度 0..1
    public var hatching: Double = 0.35
    /// 枯笔飞白
    public var dryBrush: Bool = true
    /// 画布内边距比例
    public var innerPadding: CGFloat = 0.16
    /// 是否绘制黑框
    public var framed: Bool = true

    public init() {}
}

public struct PipelineResult: Sendable {
    public let imageSize: CGSize
    public let face: FaceInfo?
    public let fullContours: [Contour]
    public let reducedContours: [Contour]
    /// 一条不抬笔的连续路径（含桥接）
    public let singlePath: [CGPoint]
    /// 单线中属于桥接的区间
    public let bridgeRanges: [Range<Int>]
    /// 最终落墨笔画
    public let segments: [InkSegment]
    /// 三角网（几何切面 / 点线拓扑）
    public let triangles: [[CGPoint]]
    /// 排线（钢笔排线）
    public let hatchLines: [(CGPoint, CGPoint, CGFloat)]
    /// 灰度图（用于明暗）
    public let grayscale: [UInt8]
    public let grayWidth: Int
    public let grayHeight: Int
    public let algorithm: AlgorithmKind
    public let timing: [String: Double]
}

public enum YihanError: Error, CustomStringConvertible {
    case invalidImage
    case noFaceDetected

    public var description: String {
        switch self {
        case .invalidImage: return "无法读取图像像素"
        case .noFaceDetected: return "未在照片中检测到人脸"
        }
    }
}
