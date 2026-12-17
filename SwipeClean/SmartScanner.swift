import Foundation
import Photos
import UIKit
import CryptoKit
import Vision
import AVFoundation
import UniformTypeIdentifiers

struct AlbumEntry: Identifiable { let id: String; let title: String }
struct CleanupRecord: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let count: Int
    let estimatedBytes: Int64
}
enum MediaSizing {
    // Public PhotoKit does not expose a cheap file-size property. This is an estimate, not original bytes.
    static func estimate(_ asset: PHAsset) -> Int64 {
        let pixels = Double(asset.pixelWidth) * Double(asset.pixelHeight)
        if asset.mediaType == .video { return Int64(max(0, asset.duration) * max(125_000, pixels * 0.40)) }
        return Int64(pixels * 0.28)
    }
    static func format(_ bytes: Int64) -> String {
        let code = UserDefaults.standard.string(forKey: "SwipeClean.language") ?? "system"
        let locale = code == "system" ? Locale.autoupdatingCurrent : Locale(identifier: code)
        let units = ["KB", "MB", "GB", "TB", "PB"]
        var value = Double(bytes) / 1000
        var index = 0
        while abs(value) >= 1000 && index < units.count - 1 { value /= 1000; index += 1 }
        if bytes != 0 && abs(bytes) < 1000 { return bytes.formatted(.number.locale(locale)) + " B" }
        return value.formatted(.number.locale(locale).precision(.fractionLength(0...2))) + " " + units[index]
    }
}
enum ScanDepth: String, Codable {
    case quick, detailed
    var isDetailed: Bool { self == .detailed }
}
struct SmartResults: Codable {
    var videoNotSampled = 0
    var similar = Set<String>()
    var duplicates = Set<String>()
    var blurry = Set<String>()
    var dark = Set<String>()
    var overexposed = Set<String>()
    var bestShots = Set<String>()
    var editedSimilar = Set<String>()
    var accidental = Set<String>()
    var raw = Set<String>()
    var closedEyes = Set<String>()
    var similarVideos = Set<String>()
    var duplicateVideos = Set<String>()
    var verifiedPhotos = Set<String>()
    var verifiedVideos = Set<String>()
    var verifiedGroups: [String: String] = [:]
    var verifiedBytes: [String: Int64] = [:]
    var verifiedResourceCount = 0
    var verificationUnavailable = 0
    var videoScanned = 0
    var videoUnavailable = 0
    var groupByID: [String: String] = [:]
    var scanned = 0
    var unavailable = 0
    func restricted(to ids: Set<String>) -> SmartResults {
        var copy = self
        copy.similar.formIntersection(ids)
        copy.duplicates.formIntersection(ids)
        copy.blurry.formIntersection(ids)
        copy.dark.formIntersection(ids)
        copy.overexposed.formIntersection(ids)
        copy.bestShots.formIntersection(ids)
        copy.editedSimilar.formIntersection(ids)
        copy.accidental.formIntersection(ids)
        copy.raw.formIntersection(ids)
        copy.closedEyes.formIntersection(ids)
        copy.similarVideos.formIntersection(ids)
        copy.duplicateVideos.formIntersection(ids)
        copy.verifiedGroups = copy.verifiedGroups.filter { ids.contains($0.key) }
        let groups = Dictionary(grouping: copy.verifiedGroups.keys, by: { copy.verifiedGroups[$0] ?? $0 })
        let validVerified = Set(groups.values.filter { $0.count > 1 }.flatMap { $0 })
        copy.verifiedGroups = copy.verifiedGroups.filter { validVerified.contains($0.key) }
        copy.verifiedPhotos.formIntersection(validVerified)
        copy.verifiedVideos.formIntersection(validVerified)
        copy.verifiedBytes = copy.verifiedBytes.filter { validVerified.contains($0.key) }
        copy.groupByID = copy.groupByID.filter { ids.contains($0.key) }
        let visual = Dictionary(grouping: copy.groupByID.keys, by: { copy.groupByID[$0] ?? $0 })
        let validVisual = Set(visual.values.filter { $0.count > 1 }.flatMap { $0 })
        copy.groupByID = copy.groupByID.filter { validVisual.contains($0.key) }
        copy.similar.formIntersection(validVisual)
        copy.bestShots.formIntersection(validVisual)
        copy.editedSimilar.formIntersection(validVisual)
        copy.duplicates.formIntersection(validVisual)
        return copy
    }
}
enum SmartScanner {
    private typealias ThumbnailSample = (UInt64, String, Double, Double, Double, VNFeaturePrintObservation?, Bool)
    // Bounded local thumbnail scan; no network downloads and no original media changes.
    static func analyze(_ assets: [PHAsset], depth: ScanDepth, progress: @escaping (Double) async -> Void) async -> SmartResults {
        let manager = PHImageManager.default()
        let edge: CGFloat = depth.isDetailed ? 384 : 192
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .fastFormat
        options.resizeMode = .fast
        var results = SmartResults()
        var thumbnailMatches: [String: String] = [:]
        var buckets: [Int: [(String, UInt64)]] = [:]
        var recent: [(id: String, print: VNFeaturePrintObservation, ratio: Double, hash: UInt64, key: String)] = []
        var fingerprints: [Int: [(id: String, print: VNFeaturePrintObservation, ratio: Double, hash: UInt64, key: String)]] = [:]
        var longRange: [(id: String, print: VNFeaturePrintObservation, ratio: Double, hash: UInt64, key: String)] = []
        var scores: [String: Double] = [:]
        var parent: [String: String] = [:]
        func root(_ id: String) -> String {
            var current = id
            while let next = parent[current], next != current { current = next }
            var path = id
            while let next = parent[path], next != current {
                parent[path] = current
                path = next
            }
            return current
        }
        func link(_ a: String, _ b: String) {
            let x = root(a), y = root(b)
            if x != y { parent[x] = y }
            results.similar.insert(a)
            results.similar.insert(b)
        }
        for (index, asset) in assets.enumerated() {
            if Task.isCancelled { break }
            let id = asset.localIdentifier
            if PHAssetResource.assetResources(for: asset).contains(where: { UTType($0.uniformTypeIdentifier)?.conforms(to: .rawImage) == true }) {
                results.raw.insert(id)
            }
            let sample: ThumbnailSample? = autoreleasepool { () -> ThumbnailSample? in
                var image: UIImage?
                manager.requestImage(for: asset, targetSize: CGSize(width: edge, height: edge), contentMode: .aspectFit, options: options) { value, _ in image = value }
                guard let cg = image?.cgImage else { return nil }
                let w = 64, h = 64
                var bytes = [UInt8](repeating: 0, count: w*h)
                let ok = bytes.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) -> Bool in
                    guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
                    ctx.interpolationQuality = .medium
                    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
                    return true
                }
                guard ok else { return nil }
                var hash: UInt64 = 0
                for y in 0..<8 { for x in 0..<8 {
                    let row = (y * 8 + 4) * w
                    let left = row + x * 7 + 3
                    let right = row + (x + 1) * 7 + 3
                    let bit = y * 8 + x
                    if bytes[left] > bytes[right] { hash |= UInt64(1) << bit }
                }}
                var sum = 0.0, sq = 0.0, n = 0.0
                for y in 1..<63 { for x in 1..<63 {
                    let i = y*w+x
                    let horizontal = Int(bytes[i - 1]) + Int(bytes[i + 1])
                    let vertical = Int(bytes[i - w]) + Int(bytes[i + w])
                    let center = 4 * Int(bytes[i])
                    let lap = Double(horizontal + vertical - center)
                    sum += lap; sq += lap*lap; n += 1
                }}
                let fingerprint = Data(SHA256.hash(data: Data(bytes))).base64EncodedString()
                let darkFraction = Double(bytes.filter { $0 < 32 }.count) / Double(bytes.count)
                let brightFraction = Double(bytes.filter { $0 > 242 }.count) / Double(bytes.count)
                var observation: VNFeaturePrintObservation?
                var eyes = false
                if depth.isDetailed {
                    let request = VNGenerateImageFeaturePrintRequest()
                    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
                    do { try handler.perform([request]); observation = request.results?.first } catch { observation = nil }
                    if !asset.mediaSubtypes.contains(.photoScreenshot) { eyes = EyeAssessment.possiblyClosed(cg) }
                }
                let key = "\(asset.pixelWidth)x\(asset.pixelHeight):" + fingerprint
                let mean: Double = sum / n
                let sharpness: Double = sq / n - pow(mean, 2.0)
                return (hash, key, sharpness, darkFraction, brightFraction, observation, eyes)
            }
            if let (hash, key, sharpness, darkFraction, brightFraction, observation, closedEyes) = sample {
                results.scanned += 1
                if closedEyes && !asset.mediaSubtypes.contains(.photoScreenshot) { results.closedEyes.insert(id) }
                let ratio = Double(asset.pixelWidth) / Double(max(1, asset.pixelHeight))
                let megapixels = Double(asset.pixelWidth) * Double(asset.pixelHeight) / 1_000_000
                scores[id] = log1p(max(0, sharpness)) + 0.25 * log1p(megapixels) - 3 * (darkFraction + brightFraction) - (closedEyes ? 4 : 0) + (asset.isFavorite ? 3 : 0)
                if !asset.mediaSubtypes.contains(.photoScreenshot), sharpness < 25, max(darkFraction, brightFraction) > 0.65 {
                    results.accidental.insert(id)
                }
                if let observation {
                    // Compare nearby images and a bounded perceptual-hash index across dates.
                    var candidates = recent
                    for band in 0..<4 {
                        let bucket = (band << 16) | Int((hash >> (band * 16)) & 0xffff)
                        candidates.append(contentsOf: fingerprints[bucket] ?? [])
                    }
                    candidates.append(contentsOf: longRange.filter { (hash ^ $0.hash).nonzeroBitCount <= 16 })
                    var seen = Set<String>()
                    for item in candidates where seen.insert(item.id).inserted {
                        var distance: Float = 0
                        do {
                            try observation.computeDistance(&distance, to: item.print)
                            // Conservative initial threshold; suggestions only. Tune on real-device samples.
                            if distance < 0.20 {
                                link(id, item.id)
                                if abs(log(max(0.01, ratio) / max(0.01, item.ratio))) > 0.13 || (distance < 0.10 && key != item.key && (hash ^ item.hash).nonzeroBitCount <= 8) {
                                    results.editedSimilar.insert(id)
                                    results.editedSimilar.insert(item.id)
                                }
                            }
                        } catch { continue }
                    }
                    recent.append((id, observation, ratio, hash, key))
                    if recent.count > 48 { recent.removeFirst() }
                    // Retain a sparse, deterministic set of anchors across the entire library.
                    let stride = max(1, (assets.count + 255) / 256)
                    if index % stride == 0 && longRange.count < 256 { longRange.append((id, observation, ratio, hash, key)) }
                    // Bound retained feature prints globally by clearing the auxiliary index after 512 images.
                    if index % 512 == 0 { fingerprints.removeAll(keepingCapacity: true) }
                    for band in 0..<4 {
                        let bucket = (band << 16) | Int((hash >> (band * 16)) & 0xffff)
                        fingerprints[bucket, default: []].append((id, observation, ratio, hash, key))
                        if fingerprints[bucket, default: []].count > 8 { fingerprints[bucket]?.removeFirst() }
                    }
                }
                if !asset.mediaSubtypes.contains(.photoScreenshot) {
                    if darkFraction > 0.82 { results.dark.insert(id) }
                    if brightFraction > 0.82 { results.overexposed.insert(id) }
                }
                if sharpness < 45 && !asset.mediaSubtypes.contains(.photoScreenshot) { results.blurry.insert(id) }
                if let previous = thumbnailMatches[key] { results.duplicates.insert(previous); results.duplicates.insert(id); link(previous, id) } else { thumbnailMatches[key] = id }
                for band in 0..<4 {
                    let bucket = (band << 16) | Int((hash >> (band*16)) & 0xffff)
                    let candidates = buckets[bucket] ?? []
                    for (other, otherHash) in candidates.suffix(32) where (hash ^ otherHash).nonzeroBitCount <= 6 {
                        link(other, id)
                    }
                    buckets[bucket] = Array(candidates.suffix(31)) + [(id, hash)]
                }
            } else { results.unavailable += 1 }
            if index % 64 == 0 { await progress(Double(index + 1) / Double(max(1,assets.count))); await Task.yield() }
        }
        var groups: [String: [String]] = [:]
        for id in results.similar { let group = root(id); groups[group, default: []].append(id); results.groupByID[id] = group }
        for group in groups.values where group.count > 1 {
            if let best = group.sorted(by: {
                let a = scores[$0] ?? 0, b = scores[$1] ?? 0
                return a == b ? $0 < $1 : a > b
            }).first { results.bestShots.insert(best) }
        }
        await progress(1)
        return results
    }
}

private enum EyeAssessment {
    // Two reliable eye landmark contours, normalized for face size and rotation.
    static func possiblyClosed(_ image: CGImage) -> Bool {
        let request = VNDetectFaceLandmarksRequest()
        do { try VNImageRequestHandler(cgImage: image, options: [:]).perform([request]) }
        catch { return false }
        let width = CGFloat(image.width), height = CGFloat(image.height)
        for face in request.results ?? [] {
            let w = face.boundingBox.width * width, h = face.boundingBox.height * height
            guard face.confidence >= 0.7, w >= 70, h >= 70,
                  let left = face.landmarks?.leftEye, let right = face.landmarks?.rightEye,
                  let a = openness(left, width: w, height: h),
                  let b = openness(right, width: w, height: h) else { continue }
            if a < 0.15 && b < 0.15 { return true }
        }
        return false
    }
    private static func openness(_ eye: VNFaceLandmarkRegion2D, width: CGFloat, height: CGFloat) -> CGFloat? {
        let pts = eye.normalizedPoints.map { CGPoint(x: $0.x * width, y: $0.y * height) }
        guard pts.count >= 4 else { return nil }
        var longest: CGFloat = 0, axis = CGPoint.zero
        for a in pts { for b in pts {
            let dx = b.x - a.x, dy = b.y - a.y
            let distance = hypot(dx, dy)
            if distance > longest { longest = distance; axis = CGPoint(x: dx, y: dy) }
        }}
        guard longest >= 6 else { return nil }
        let projections = pts.map { (-axis.y * $0.x + axis.x * $0.y) / longest }
        guard let lo = projections.min(), let hi = projections.max() else { return nil }
        return (hi - lo) / longest
    }
}

enum VideoSimilarity {
    private struct Sample {
        let id: String
        let duration: Double
        let frames: [UInt64]
    }
    static func scan(_ videos: [PHAsset], into initial: SmartResults, depth: ScanDepth, progress: @escaping (Double) async -> Void) async -> SmartResults {
        var result = initial
        // Limit candidate comparisons by duration and bounded windows; no iCloud downloads.
        var buckets: [Int: [Sample]] = [:]
        let counts = Dictionary(grouping: videos.filter { $0.duration.isFinite && $0.duration >= 0.5 }, by: { Int((log($0.duration) * 12).rounded(.down)) }).mapValues(\.count)
        for (index, video) in videos.enumerated() {
            if Task.isCancelled { break }
            if !depth.isDetailed, video.duration.isFinite, video.duration >= 0.5 {
                let bucket = Int((log(video.duration) * 12).rounded(.down))
                if (bucket - 1...bucket + 1).reduce(0, { $0 + (counts[$1] ?? 0) }) <= 1 {
                    result.videoNotSampled += 1
                    if index % 32 == 0 { await progress(Double(index + 1) / Double(max(1, videos.count))) }
                    continue
                }
            }
            if video.duration.isFinite, video.duration >= 0.5, let hashes = await sample(video), hashes.count == 3 {
                result.videoScanned += 1
                let item = Sample(id: video.localIdentifier, duration: video.duration, frames: hashes)
                let bucket = Int((log(max(0.5, video.duration)) * 12).rounded(.down))
                for key in (bucket - 1)...(bucket + 1) {
                    for other in buckets[key, default: []].suffix(64) {
                        guard abs(item.duration - other.duration) <= max(0.15, min(item.duration, other.duration) * 0.08) else { continue }
                        let distances = zip(item.frames, other.frames).map { ($0.0 ^ $0.1).nonzeroBitCount }
                        if distances.allSatisfy({ $0 <= 7 }) {
                            result.similarVideos.insert(item.id); result.similarVideos.insert(other.id)
                        }
                        if distances.allSatisfy({ $0 <= 1 }), abs(item.duration - other.duration) <= 0.2 {
                            result.duplicateVideos.insert(item.id); result.duplicateVideos.insert(other.id)
                        }
                    }
                }
                buckets[bucket, default: []].append(item)
                if buckets[bucket, default: []].count > 64 { buckets[bucket]?.removeFirst() }
            } else { result.videoUnavailable += 1 }
            if index % 10 == 0 { await progress(Double(index + 1) / Double(max(1, videos.count))) }
        }
        await progress(1)
        return result
    }
    private static func sample(_ video: PHAsset) async -> [UInt64]? {
        let asset: AVAsset? = await withCheckedContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = false
            PHImageManager.default().requestAVAsset(forVideo: video, options: options) { asset, _, _ in
                continuation.resume(returning: asset)
            }
        }
        guard let asset else { return nil }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 128, height: 128)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.12, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.12, preferredTimescale: 600)
        var hashes: [UInt64] = []
        for fraction in [0.15, 0.5, 0.85] {
            if Task.isCancelled { return nil }
            do {
                let frame = try await generator.image(at: CMTime(seconds: video.duration * fraction, preferredTimescale: 600)).image
                guard let hash = hash(frame) else { return nil }
                hashes.append(hash)
            } catch { return nil }
        }
        return hashes
    }
    private static func hash(_ image: CGImage) -> UInt64? {
        var pixels = [UInt8](repeating: 0, count: 72)
        let ok = pixels.withUnsafeMutableBytes { ptr -> Bool in
            guard let ctx = CGContext(data: ptr.baseAddress, width: 9, height: 8, bitsPerComponent: 8, bytesPerRow: 9, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: 9, height: 8))
            return true
        }
        guard ok else { return nil }
        var value: UInt64 = 0
        for y in 0..<8 { for x in 0..<8 {
            if pixels[y*9+x] > pixels[y*9+x+1] { value |= UInt64(1) << (y*8+x) }
        }}
        return value
    }
}
