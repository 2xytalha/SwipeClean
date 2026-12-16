import Foundation
import Photos
import UIKit
import CryptoKit
import Vision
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
struct SmartResults {
    var similar = Set<String>()
    var duplicates = Set<String>()
    var blurry = Set<String>()
    var dark = Set<String>()
    var overexposed = Set<String>()
    var bestShots = Set<String>()
    var editedSimilar = Set<String>()
    var accidental = Set<String>()
    var raw = Set<String>()
    var scanned = 0
    var unavailable = 0
}
enum SmartScanner {
    // Bounded local thumbnail scan; no network downloads and no original media changes.
    static func analyze(_ assets: [PHAsset], progress: @escaping (Double) async -> Void) async -> SmartResults {
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .fastFormat
        options.resizeMode = .fast
        var results = SmartResults()
        var exact: [String: String] = [:]
        var buckets: [Int: [(String, UInt64)]] = [:]
        var recent: [(id: String, print: VNFeaturePrintObservation, ratio: Double)] = []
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
            let sample: (UInt64, String, Double, Double, Double, VNFeaturePrintObservation?)? = autoreleasepool {
                var image: UIImage?
                manager.requestImage(for: asset, targetSize: CGSize(width: 224, height: 224), contentMode: .aspectFit, options: options) { value, _ in image = value }
                guard let cg = image?.cgImage else { return nil }
                let w = 64, h = 64
                var bytes = [UInt8](repeating: 0, count: w*h)
                let ok = bytes.withUnsafeMutableBytes { buffer -> Bool in
                    guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
                    ctx.interpolationQuality = .medium
                    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
                    return true
                }
                guard ok else { return nil }
                var hash: UInt64 = 0
                for y in 0..<8 { for x in 0..<8 {
                    if bytes[(y*8+4)*w+x*7+3] > bytes[(y*8+4)*w+(x+1)*7+3] { hash |= UInt64(1) << (y*8+x) }
                }}
                var sum = 0.0, sq = 0.0, n = 0.0
                for y in 1..<63 { for x in 1..<63 {
                    let i = y*w+x
                    let lap = Double(Int(bytes[i-1])+Int(bytes[i+1])+Int(bytes[i-w])+Int(bytes[i+w])-4*Int(bytes[i]))
                    sum += lap; sq += lap*lap; n += 1
                }}
                let fingerprint = SHA256.hash(data: Data(bytes)).map { String(format: "%02x", $0) }.joined()
                let darkFraction = Double(bytes.filter { $0 < 32 }.count) / Double(bytes.count)
                let brightFraction = Double(bytes.filter { $0 > 242 }.count) / Double(bytes.count)
                let request = VNGenerateImageFeaturePrintRequest()
                let handler = VNImageRequestHandler(cgImage: cg, options: [:])
                let observation: VNFeaturePrintObservation?
                do { try handler.perform([request]); observation = request.results?.first } catch { observation = nil }
                return (hash, "\(asset.pixelWidth)x\(asset.pixelHeight):"+fingerprint, sq/n - pow(sum/n,2), darkFraction, brightFraction, observation)
            }
            if let (hash, key, sharpness, darkFraction, brightFraction, observation) = sample {
                results.scanned += 1
                let ratio = Double(asset.pixelWidth) / Double(max(1, asset.pixelHeight))
                let megapixels = Double(asset.pixelWidth) * Double(asset.pixelHeight) / 1_000_000
                scores[id] = log1p(max(0, sharpness)) + 0.25 * log1p(megapixels) - 3 * (darkFraction + brightFraction) + (asset.isFavorite ? 3 : 0)
                if !asset.mediaSubtypes.contains(.photoScreenshot), sharpness < 25, max(darkFraction, brightFraction) > 0.65 {
                    results.accidental.insert(id)
                }
                if let observation {
                    for item in recent {
                        var distance: Float = 0
                        do {
                            try observation.computeDistance(&distance, to: item.print)
                            // Conservative initial threshold; suggestions only. Tune on real-device samples.
                            if distance < 0.20 {
                                link(id, item.id)
                                if abs(log(max(0.01, ratio) / max(0.01, item.ratio))) > 0.13 {
                                    results.editedSimilar.insert(id)
                                    results.editedSimilar.insert(item.id)
                                }
                            }
                        } catch { continue }
                    }
                    recent.append((id, observation, ratio))
                    if recent.count > 48 { recent.removeFirst() }
                }
                if !asset.mediaSubtypes.contains(.photoScreenshot) {
                    if darkFraction > 0.82 { results.dark.insert(id) }
                    if brightFraction > 0.82 { results.overexposed.insert(id) }
                }
                if sharpness < 45 && !asset.mediaSubtypes.contains(.photoScreenshot) { results.blurry.insert(id) }
                if let previous = exact[key] { results.duplicates.insert(previous); results.duplicates.insert(id); link(previous, id) } else { exact[key] = id }
                for band in 0..<4 {
                    let bucket = (band << 16) | Int((hash >> (band*16)) & 0xffff)
                    let candidates = buckets[bucket] ?? []
                    for (other, otherHash) in candidates.suffix(32) where (hash ^ otherHash).nonzeroBitCount <= 6 {
                        link(other, id)
                    }
                    buckets[bucket] = Array(candidates.suffix(31)) + [(id, hash)]
                }
            } else { results.unavailable += 1 }
            if index % 200 == 0 { await progress(Double(index + 1) / Double(max(1,assets.count))) }
        }
        var groups: [String: [String]] = [:]
        for id in results.similar { groups[root(id), default: []].append(id) }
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
