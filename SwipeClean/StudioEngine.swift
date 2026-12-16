import Foundation
import Photos
import AVFoundation
import UIKit
import ImageIO
import UniformTypeIdentifiers

enum StudioTool: String, CaseIterable, Identifiable {
    case photoCompress, videoCompress, targetSize, photoConvert, videoConvert, trim, gif, frame, resize, compare
    var id: String { rawValue }
    var title: String {
        switch self {
        case .photoCompress: "Batch photo compression"
        case .videoCompress: "Batch video compression"
        case .targetSize: "Target file size"
        case .photoConvert: "Image format conversion"
        case .videoConvert: "Video resolution and FPS"
        case .trim: "Trim video"
        case .gif: "Video to GIF"
        case .frame: "Extract video frame"
        case .resize: "Batch photo resize"
        case .compare: "Quality comparison"
        }
    }
    var symbol: String {
        switch self {
        case .photoCompress: "photo"
        case .videoCompress: "video"
        case .targetSize: "scope"
        case .photoConvert: "arrow.triangle.2.circlepath"
        case .videoConvert: "film"
        case .trim: "scissors"
        case .gif: "play.rectangle"
        case .frame: "photo.on.rectangle"
        case .resize: "arrow.up.left.and.arrow.down.right"
        case .compare: "rectangle.split.2x1"
        }
    }
    var videoOnly: Bool { [.videoCompress, .videoConvert, .trim, .gif, .frame].contains(self) }
    var photoOnly: Bool { [.photoCompress, .photoConvert, .resize].contains(self) }
    var single: Bool { [.trim, .gif, .frame, .compare].contains(self) }
    func accepts(_ asset: PHAsset) -> Bool {
        if videoOnly { return asset.mediaType == .video }
        if photoOnly { return asset.mediaType == .image && !asset.mediaSubtypes.contains(.photoLive) }
        return asset.mediaType == .video || (asset.mediaType == .image && !asset.mediaSubtypes.contains(.photoLive))
    }
}
enum StudioFormat: String, CaseIterable, Identifiable {
    case jpeg = "JPEG", png = "PNG", heic = "HEIC"
    var id: String { rawValue }
    var type: UTType {
        switch self { case .jpeg: .jpeg; case .png: .png; case .heic: .heic }
    }
}
struct StudioSettings {
    var quality: Double = 0.75
    var maxSide: Int = 1920
    var format: StudioFormat = .jpeg
    var targetMB: Double = 2
    var fps: Int = 30
    var start: Double = 0
    var end: Double = 1
    var frameTime: Double = 0
}
struct StudioOutput: Identifiable {
    let id = UUID()
    let asset: PHAsset
    let url: URL
    let originalBytes: Int64?
    let bytes: Int64
    let targetBytes: Int64?
    let isVideo: Bool
    let isGIF: Bool
    var originalEstimate: Int64 { originalBytes ?? MediaSizing.estimate(asset) }
}
enum StudioError: LocalizedError {
    case unavailable, unsupported, empty, invalidRange, exportFailed
    var errorDescription: String? {
        switch self {
        case .unavailable: AppLanguage.localized("Media resource unavailable")
        case .unsupported: AppLanguage.localized("This media format is not supported")
        case .empty: AppLanguage.localized("The output is empty")
        case .invalidRange: AppLanguage.localized("Choose a valid time range")
        case .exportFailed: AppLanguage.localized("Unable to export media")
        }
    }
}

enum StudioEngine {
    static func process(_ asset: PHAsset, tool: StudioTool, settings: StudioSettings, folder: URL) async throws -> StudioOutput {
        try Task.checkCancellation()
        if asset.mediaType == .video {
            return try await processVideo(asset, tool: tool, settings: settings, folder: folder)
        }
        guard asset.mediaType == .image, !asset.mediaSubtypes.contains(.photoLive) else { throw StudioError.unsupported }
        let data = try await photoData(asset)
        let format: StudioFormat = tool == .photoConvert ? settings.format : .jpeg
        let target = tool == .targetSize ? Int64(settings.targetMB * 1_000_000) : nil
        let maxSide = tool == .photoConvert ? max(asset.pixelWidth, asset.pixelHeight) : settings.maxSide
        let worker = Task.detached(priority: .userInitiated) {
            try encodePhoto(data: data, format: format, maxSide: maxSide, quality: settings.quality, target: target)
        }
        let encoded = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
        try Task.checkCancellation()
        let url = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(format.type.preferredFilenameExtension ?? "jpg")
        guard let source = CGImageSourceCreateWithData(encoded as CFData, nil), CGImageSourceGetCount(source) > 0 else { throw StudioError.exportFailed }
        try encoded.write(to: url, options: .atomic)
        return try output(asset, url, original: Int64(data.count), target: target, video: false, gif: false)
    }

    private static func photoData(_ asset: PHAsset) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let options = PHImageRequestOptions()
            options.version = .current
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, info in
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                if let error = info?[PHImageErrorKey] as? Error { continuation.resume(throwing: error) }
                else if (info?[PHImageCancelledKey] as? Bool) == true { continuation.resume(throwing: CancellationError()) }
                else if let data, !data.isEmpty { continuation.resume(returning: data) }
                else { continuation.resume(throwing: StudioError.unavailable) }
            }
        }
    }

    private static func encodePhoto(data: Data, format: StudioFormat, maxSide: Int, quality: Double, target: Int64?) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw StudioError.unavailable }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let sourceWidth = properties?[kCGImagePropertyPixelWidth] as? Int ?? maxSide
        let sourceHeight = properties?[kCGImagePropertyPixelHeight] as? Int ?? maxSide
        var side = max(1, min(16000, maxSide, max(sourceWidth, sourceHeight)))
        var smallest: Data?
        for _ in 0..<8 {
            try Task.checkCancellation()
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side, kCGImageSourceShouldCacheImmediately: true]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw StudioError.unavailable }
            let qualities = target == nil ? [quality] : [quality, 0.65, 0.5, 0.35, 0.2, 0.1].filter { $0 <= quality + 0.001 }
            for q in qualities {
                let buffer = NSMutableData()
                guard let destination = CGImageDestinationCreateWithData(buffer as CFMutableData, format.type.identifier as CFString, 1, nil) else { throw StudioError.unsupported }
                let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: q]
                CGImageDestinationAddImage(destination, image, properties as CFDictionary)
                guard CGImageDestinationFinalize(destination), buffer.length > 0 else { throw StudioError.exportFailed }
                let result = buffer as Data
                if smallest == nil || result.count < smallest!.count { smallest = result }
                if target == nil || Int64(result.count) <= target! { return result }
            }
            if side <= 128 { break }
            side = max(128, Int(Double(side) * 0.72))
        }
        guard let smallest else { throw StudioError.exportFailed }
        return smallest
    }

    static func avAsset(_ asset: PHAsset) async throws -> AVAsset {
        try await withCheckedThrowingContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.version = .current
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { av, _, info in
                if let av { continuation.resume(returning: av) }
                else if let error = info?[PHImageErrorKey] as? Error { continuation.resume(throwing: error) }
                else { continuation.resume(throwing: StudioError.unavailable) }
            }
        }
    }

    private static func processVideo(_ asset: PHAsset, tool: StudioTool, settings: StudioSettings, folder: URL) async throws -> StudioOutput {
        let av = try await avAsset(asset)
        let duration = try await av.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw StudioError.unavailable }
        let original = (av as? AVURLAsset).flatMap { try? $0.url.resourceValues(forKeys: [.fileSizeKey]).fileSize }.map(Int64.init)
        let target = tool == .targetSize ? Int64(settings.targetMB * 1_000_000) : nil
        if tool == .gif || tool == .frame {
            let generator = AVAssetImageGenerator(asset: av)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: tool == .gif ? min(640, settings.maxSide) : settings.maxSide, height: tool == .gif ? min(640, settings.maxSide) : settings.maxSide)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            let url = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(tool == .gif ? "gif" : "jpg")
            if tool == .frame {
                let t = min(max(0, settings.frameTime), max(0, duration - 0.05))
                let image = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
                guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw StudioError.exportFailed }
                CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
                guard CGImageDestinationFinalize(dest) else { throw StudioError.exportFailed }
            } else {
                let start = max(0, min(settings.start, duration))
                let end = min(duration, settings.end, start + 10)
                guard end > start else { throw StudioError.invalidRange }
                let fps = min(12, max(4, settings.fps))
                let count = max(1, Int((end-start) * Double(fps)))
                guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, count, nil) else { throw StudioError.exportFailed }
                CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
                for index in 0..<count {
                    try Task.checkCancellation()
                    let t = min(end - 0.001, start + Double(index)/Double(fps))
                    let frame = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
                    CGImageDestinationAddImage(dest, frame, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.0/Double(fps)]] as CFDictionary)
                }
                guard CGImageDestinationFinalize(dest) else { throw StudioError.exportFailed }
            }
            return try output(asset, url, original: original, target: nil, video: false, gif: tool == .gif)
        }

        if let target {
            let url = try await TargetVideoEncoder.encode(av, duration: duration, target: target, maxSide: settings.maxSide, folder: folder)
            return try output(asset, url, original: original, target: target, video: true, gif: false)
        }
        let presets: [String]
        if tool == .videoConvert || tool == .trim {
            presets = [AVAssetExportPresetHighestQuality]
        } else {
            presets = [settings.maxSide >= 1920 ? AVAssetExportPreset1920x1080 : settings.maxSide >= 1280 ? AVAssetExportPreset1280x720 : AVAssetExportPreset640x480]
        }
        var best: StudioOutput?
        for preset in presets {
            try Task.checkCancellation()
            let url = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
            guard let exporter = AVAssetExportSession(asset: av, presetName: preset), exporter.supportedFileTypes.contains(.mp4) else { continue }
            exporter.outputURL = url
            exporter.outputFileType = .mp4
            exporter.shouldOptimizeForNetworkUse = true
            if tool == .trim {
                let start = max(0, min(settings.start, duration))
                let end = max(0, min(settings.end, duration))
                guard end - start >= 0.1 else { throw StudioError.invalidRange }
                exporter.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), duration: CMTime(seconds: end-start, preferredTimescale: 600))
            }
            if tool == .videoConvert {
                exporter.videoComposition = try await composition(av, maxSide: settings.maxSide, fps: settings.fps, duration: duration)
            }
            await withTaskCancellationHandler(operation: { await exporter.export() }, onCancel: { exporter.cancelExport() })
            try Task.checkCancellation()
            guard exporter.status == .completed else { try? FileManager.default.removeItem(at: url); continue }
            let value = try output(asset, url, original: original, target: target, video: true, gif: false)
            let check = AVURLAsset(url: url)
            let expected = tool == .trim ? min(duration, settings.end) - max(0, settings.start) : duration
            do { try await TargetVideoEncoder.validate(check, source: av, expected: expected) }
            catch { try? FileManager.default.removeItem(at: url); throw error }
            if let old = best {
                if old.bytes <= value.bytes { try? FileManager.default.removeItem(at: url) }
                else { try? FileManager.default.removeItem(at: old.url); best = value }
            } else { best = value }
            if target == nil || (best?.bytes ?? Int64.max) <= target! { break }
        }
        guard let best else { throw StudioError.exportFailed }
        return best
    }

    static func composition(_ asset: AVAsset, maxSide: Int, fps: Int, duration: Double) async throws -> AVMutableVideoComposition {
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw StudioError.unavailable }
        let size = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let bounds = CGRect(origin: .zero, size: size).applying(transform).standardized
        guard bounds.width > 0, bounds.height > 0 else { throw StudioError.unsupported }
        let scale = min(1, CGFloat(maxSide) / max(bounds.width, bounds.height))
        let w = max(2, floor(bounds.width * scale / 2) * 2)
        let h = max(2, floor(bounds.height * scale / 2) * 2)
        let fitted = transform.concatenating(CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY)).concatenating(CGAffineTransform(scaleX: w / bounds.width, y: h / bounds.height))
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
        layer.setTransform(fitted, at: .zero)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600))
        instruction.layerInstructions = [layer]
        let composition = AVMutableVideoComposition()
        composition.renderSize = CGSize(width: w, height: h)
        composition.frameDuration = CMTime(value: 1, timescale: Int32(max(1, fps)))
        composition.instructions = [instruction]
        return composition
    }

    private static func output(_ asset: PHAsset, _ url: URL, original: Int64?, target: Int64?, video: Bool, gif: Bool) throws -> StudioOutput {
        let bytes = Int64(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        guard bytes > 0 else { throw StudioError.empty }
        return StudioOutput(asset: asset, url: url, originalBytes: original, bytes: bytes, targetBytes: target, isVideo: video, isGIF: gif)
    }

    static func save(_ output: StudioOutput) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: output.isVideo ? .video : .photo, fileURL: output.url, options: nil)
        }
    }

    static func preview(_ output: StudioOutput) async -> UIImage? {
        if output.isVideo {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: output.url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 2048, height: 2048)
            if let image = try? await generator.image(at: .zero).image { return UIImage(cgImage: image) }
            return nil
        }
        guard let source = CGImageSourceCreateWithURL(output.url as CFURL, nil),
              let frame = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 2048] as CFDictionary) else { return nil }
        return UIImage(cgImage: frame)
    }
}
