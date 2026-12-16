import Foundation
import Photos
import UIKit
import CryptoKit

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
        for (index, asset) in assets.enumerated() {
            let id = asset.localIdentifier
            let sample: (UInt64, String, Double, Double, Double)? = autoreleasepool {
                var image: UIImage?
                manager.requestImage(for: asset, targetSize: CGSize(width: 96, height: 96), contentMode: .aspectFit, options: options) { value, _ in image = value }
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
                return (hash, "\(asset.pixelWidth)x\(asset.pixelHeight):"+fingerprint, sq/n - pow(sum/n,2), darkFraction, brightFraction)
            }
            if let (hash, key, sharpness, darkFraction, brightFraction) = sample {
                results.scanned += 1
                if !asset.mediaSubtypes.contains(.photoScreenshot) {
                    if darkFraction > 0.82 { results.dark.insert(id) }
                    if brightFraction > 0.82 { results.overexposed.insert(id) }
                }
                if sharpness < 45 && !asset.mediaSubtypes.contains(.photoScreenshot) { results.blurry.insert(id) }
                if let previous = exact[key] { results.duplicates.insert(previous); results.duplicates.insert(id) } else { exact[key] = id }
                for band in 0..<4 {
                    let bucket = (band << 16) | Int((hash >> (band*16)) & 0xffff)
                    let candidates = buckets[bucket] ?? []
                    for (other, otherHash) in candidates.suffix(32) where (hash ^ otherHash).nonzeroBitCount <= 6 {
                        results.similar.insert(other); results.similar.insert(id)
                    }
                    buckets[bucket] = Array(candidates.suffix(31)) + [(id, hash)]
                }
            } else { results.unavailable += 1 }
            if index % 200 == 0 { await progress(Double(index + 1) / Double(max(1,assets.count))) }
        }
        await progress(1)
        return results
    }
}
