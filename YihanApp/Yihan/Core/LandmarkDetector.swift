import CoreGraphics
import Foundation
import Vision

/// Apple Vision 人脸语义关键点提取（纯本机、离线）
/// iOS 27+ / macOS 27+ 使用 revision4（98 点）；iOS 18+ / macOS 15+ 退回 revision3（76 点群）
public enum LandmarkDetector {

    private static func regionDefinitions() -> [(key: String, label: String, get: (FaceObservation.Landmarks2D) -> FaceObservation.Landmarks2D.Region)] {
        [
            ("faceContour", "脸部轮廓", { $0.faceContour }),
            ("leftEyebrow", "左眉", { $0.leftEyebrow }),
            ("rightEyebrow", "右眉", { $0.rightEyebrow }),
            ("leftEye", "左眼", { $0.leftEye }),
            ("rightEye", "右眼", { $0.rightEye }),
            ("leftPupil", "左瞳孔", { $0.leftPupil }),
            ("rightPupil", "右瞳孔", { $0.rightPupil }),
            ("noseCrest", "鼻梁", { $0.noseCrest }),
            ("nose", "鼻部", { $0.nose }),
            ("medianLine", "面部中线", { $0.medianLine }),
            ("outerLips", "外唇", { $0.outerLips }),
            ("innerLips", "内唇", { $0.innerLips })
        ]
    }

    public static func detect(in image: CGImage) async throws -> FaceInfo? {
        var revisions: [(DetectFaceLandmarksRequest.Revision, Int)] = [(.revision3, 3)]
        if #available(macOS 27.0, iOS 27.0, *) {
            revisions.insert((.revision4, 4), at: 0)
        }

        var lastError: Error?
        for (revision, revisionNumber) in revisions {
            let request = DetectFaceLandmarksRequest(revision)
            do {
                let results = try await request.perform(on: image)
                guard let observation = results.first, observation.landmarks != nil else { continue }
                return buildFace(observation, revision: revisionNumber, image: image)
            } catch {
                lastError = error
            }
        }
        #if targetEnvironment(simulator)
        // 模拟器不实现 Vision 人脸检测器；内置测试照片使用 macOS Vision 预先算出的真实点位兜底
        if let cached = cachedSampleFace(for: image) {
            NSLog("[yihan] 模拟器使用内置测试照片缓存点位 \(cached.pointCount)")
            return cached
        }
        #endif
        if let lastError { throw lastError }
        return nil
    }

    #if targetEnvironment(simulator)
    private static func cachedSampleFace(for image: CGImage) -> FaceInfo? {
        guard let url = Bundle.main.url(forResource: "sample_landmarks", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let w = obj["width"] as? Int, let h = obj["height"] as? Int,
              w == image.width, h == image.height,
              let items = obj["landmarks"] as? [[String: Any]] else { return nil }
        let size = CGSize(width: w, height: h)
        let landmarks: [Landmark] = items.compactMap { d in
            guard let index = d["index"] as? Int,
                  let region = d["region"] as? String,
                  let regionIndex = d["regionIndex"] as? Int,
                  let x = d["x"] as? Double, let y = d["y"] as? Double,
                  let label = d["label"] as? String else { return nil }
            return Landmark(index: index, region: region, regionIndex: regionIndex,
                            point: CGPoint(x: x, y: y), label: label)
        }
        guard !landmarks.isEmpty else { return nil }
        return FaceInfo(
            boundingBox: landmarksBounds(landmarks, in: size),
            roll: obj["roll"] as? Double,
            yaw: obj["yaw"] as? Double,
            pitch: obj["pitch"] as? Double,
            revision: obj["revision"] as? Int ?? 4,
            landmarks: landmarks
        )
    }
    #endif

    private static func buildFace(
        _ observation: FaceObservation,
        revision revisionNumber: Int,
        image: CGImage
    ) -> FaceInfo {
        let size = CGSize(width: image.width, height: image.height)

        var landmarks: [Landmark] = []
        var seen = Set<String>()
        if let lm = observation.landmarks {
            var index = 0
            for def in regionDefinitions() {
                let region = def.get(lm)
                let pts = region.pointsInImageCoordinates(size, origin: .upperLeft)
                for (i, p) in pts.enumerated() {
                    // 分区之间可能共享点位，按坐标去重，保留首次出现的语义标签
                    let key = "\(Int((p.x * 2).rounded()))_\(Int((p.y * 2).rounded()))"
                    if seen.contains(key) { continue }
                    seen.insert(key)
                    landmarks.append(Landmark(
                        index: index,
                        region: def.key,
                        regionIndex: i,
                        point: p,
                        label: "\(def.label) #\(i)"
                    ))
                    index += 1
                }
            }
        }
        let rect = landmarksBounds(landmarks, in: size)
        return FaceInfo(
            boundingBox: rect,
            roll: observation.roll.converted(to: .degrees).value,
            yaw: observation.yaw.converted(to: .degrees).value,
            pitch: observation.pitch.converted(to: .degrees).value,
            revision: revisionNumber,
            landmarks: landmarks
        )
    }

    private static func landmarksBounds(_ landmarks: [Landmark], in size: CGSize) -> CGRect {
        guard !landmarks.isEmpty else { return .zero }
        let xs = landmarks.map(\.point.x), ys = landmarks.map(\.point.y)
        let minX = xs.min()!, maxX = xs.max()!, minY = ys.min()!, maxY = ys.max()!
        let padX = (maxX - minX) * 0.08, padY = (maxY - minY) * 0.08
        return CGRect(
            x: max(0, minX - padX),
            y: max(0, minY - padY),
            width: min(size.width, maxX + padX) - max(0, minX - padX),
            height: min(size.height, maxY + padY) - max(0, minY - padY)
        )
    }
}
