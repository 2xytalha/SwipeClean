import Foundation
import AVFoundation
import CoreVideo
import AudioToolbox

// Target size is a bitrate budget, never a time or file-length truncation.
enum TargetVideoEncoder {
    static func encode(_ source: AVAsset, duration: Double, target: Int64, maxSide: Int, folder: URL) async throws -> URL {
        guard duration.isFinite, duration > 0, target > 0,
              let track = try await source.loadTracks(withMediaType: .video).first else { throw StudioError.unavailable }
        let audioTracks = try await source.loadTracks(withMediaType: .audio)
        let nominal = try await track.load(.nominalFrameRate)
        let fps = max(1, min(60, nominal.isFinite && nominal > 0 ? Int(nominal.rounded()) : 30))
        let audioRate = audioTracks.isEmpty ? 0 : 64_000
        let sourceRate = try await track.load(.estimatedDataRate)
        let budget = Double(target) * 8 * 0.94 / duration - Double(audioRate)
        var rate = Int(max(64_000, min(35_000_000, budget, sourceRate > 0 && sourceRate.isFinite ? Double(sourceRate) : 35_000_000)))
        var best: (url: URL, bytes: Int64)?
        do {
            for attempt in 0..<3 {
                try Task.checkCancellation()
                let edge = min(maxSide, rate < 250_000 ? 480 : rate < 650_000 ? 720 : rate < 1_500_000 ? 1280 : maxSide)
                let url = folder.appendingPathComponent(UUID().uuidString + ".mp4")
                do {
                    try await write(source, tracks: [track], audio: audioTracks, duration: duration, maxSide: edge, fps: fps, bitrate: rate, audioRate: audioRate, url: url)
                    let bytes = Int64(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
                    guard bytes > 0 else { throw StudioError.empty }
                    if best == nil || bytes < best!.bytes {
                        if let best { try? FileManager.default.removeItem(at: best.url) }
                        best = (url, bytes)
                    } else { try? FileManager.default.removeItem(at: url) }
                    if bytes <= target { break }
                    let next = max(64_000, Int(min(Double(rate), Double(rate) * Double(target) / Double(bytes) * 0.90)))
                    if next >= rate || attempt == 2 { break }
                    rate = next
                } catch {
                    try? FileManager.default.removeItem(at: url)
                    if Task.isCancelled { throw CancellationError() }
                    if best == nil { throw error }
                    break
                }
            }
            guard let best else { throw StudioError.exportFailed }
            return best.url
        } catch {
            if let best { try? FileManager.default.removeItem(at: best.url) }
            throw error
        }
    }

    private static func write(_ source: AVAsset, tracks: [AVAssetTrack], audio: [AVAssetTrack], duration: Double, maxSide: Int, fps: Int, bitrate: Int, audioRate: Int, url: URL) async throws {
        let composition = try await StudioEngine.composition(source, maxSide: maxSide, fps: fps, duration: duration)
        let reader = try AVAssetReader(asset: source)
        let video = AVAssetReaderVideoCompositionOutput(videoTracks: tracks, videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
        video.videoComposition = composition
        video.alwaysCopiesSampleData = false
        guard reader.canAdd(video) else { throw StudioError.unsupported }
        reader.add(video)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let vi = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(composition.renderSize.width),
            AVVideoHeightKey: Int(composition.renderSize.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate, AVVideoExpectedSourceFrameRateKey: fps, AVVideoMaxKeyFrameIntervalKey: fps * 2]
        ])
        vi.expectsMediaDataInRealTime = false
        guard writer.canAdd(vi) else { throw StudioError.unsupported }
        writer.add(vi)
        var ao: AVAssetReaderAudioMixOutput?
        var ai: AVAssetWriterInput?
        if !audio.isEmpty {
            let output = AVAssetReaderAudioMixOutput(audioTracks: audio, audioSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false, AVNumberOfChannelsKey: 2, AVSampleRateKey: 44_100])
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVEncoderBitRateKey: audioRate, AVNumberOfChannelsKey: 2, AVSampleRateKey: 44_100])
            input.expectsMediaDataInRealTime = false
            guard reader.canAdd(output), writer.canAdd(input) else { throw StudioError.unsupported }
            reader.add(output); writer.add(input); ao = output; ai = input
        }
        guard writer.startWriting() else { throw writer.error ?? StudioError.exportFailed }
        writer.startSession(atSourceTime: .zero)
        guard reader.startReading() else { writer.cancelWriting(); throw reader.error ?? StudioError.exportFailed }
        var videoDone = false, audioDone = ao == nil
        var lastProgress = Date()
        do {
            while !videoDone || !audioDone {
                try Task.checkCancellation()
                guard writer.status == .writing, reader.status != .failed, reader.status != .cancelled else { throw writer.error ?? reader.error ?? StudioError.exportFailed }
                var advanced = false
                if !videoDone && vi.isReadyForMoreMediaData {
                    try autoreleasepool {
                        if let sample = video.copyNextSampleBuffer() {
                            guard vi.append(sample) else { throw writer.error ?? StudioError.exportFailed }
                        } else { vi.markAsFinished(); videoDone = true }
                    }
                    advanced = true
                }
                if !audioDone, let ao, let ai, ai.isReadyForMoreMediaData {
                    try autoreleasepool {
                        if let sample = ao.copyNextSampleBuffer() {
                            guard ai.append(sample) else { throw writer.error ?? StudioError.exportFailed }
                        } else { ai.markAsFinished(); audioDone = true }
                    }
                    advanced = true
                }
                if advanced { lastProgress = Date() }
                else {
                    guard Date().timeIntervalSince(lastProgress) < 60 else { throw StudioError.exportFailed }
                    try await Task.sleep(for: .milliseconds(5))
                }
            }
            guard reader.status == .completed else { throw reader.error ?? StudioError.exportFailed }
            try Task.checkCancellation()
            await withTaskCancellationHandler(operation: { await writer.finishWriting() }, onCancel: { writer.cancelWriting() })
            try Task.checkCancellation()
            guard writer.status == .completed else { throw writer.error ?? StudioError.exportFailed }
            try await validate(AVURLAsset(url: url), source: source, expected: duration)
        } catch {
            reader.cancelReading()
            if writer.status == .writing { writer.cancelWriting() }
            throw error
        }
    }

    static func validate(_ output: AVAsset, source: AVAsset, expected: Double) async throws {
        let actual = try await output.load(.duration).seconds
        let tolerance = min(0.75, max(0.15, expected * 0.01))
        guard expected > 0, actual.isFinite, actual > 0, abs(actual - expected) <= tolerance,
              let track = try await output.loadTracks(withMediaType: .video).first else { throw StudioError.exportFailed }
        let size = try await track.load(.naturalSize)
        guard size.width > 0, size.height > 0 else { throw StudioError.exportFailed }
        let originalAudio = try await source.loadTracks(withMediaType: .audio)
        if !originalAudio.isEmpty {
            guard !((try await output.loadTracks(withMediaType: .audio)).isEmpty) else { throw StudioError.exportFailed }
        }
    }
}
