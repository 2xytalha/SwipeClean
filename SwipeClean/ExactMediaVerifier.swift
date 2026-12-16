import Foundation
import Photos
import CryptoKit
import UniformTypeIdentifiers

// Only simple, unedited, single-resource assets may be labeled byte-identical.
// Live Photos, RAW sidecars and edited variants remain visual suggestions.
enum ExactMediaVerifier {
    private struct MetadataKey: Hashable {
        let kind: Int
        let width: Int
        let height: Int
        let durationBucket: Int64
        let uti: String
    }
    private struct Candidate {
        let id: String
        let video: Bool
        let resource: PHAssetResource
    }
    private final class DigestAccumulator: @unchecked Sendable {
        private let lock = NSLock()
        private var hasher = SHA256()
        private var count: Int64 = 0
        private var cancelled = false
        private var finished = false
        private var request: PHAssetResourceDataRequestID?
        func append(_ data: Data) {
            lock.lock(); defer { lock.unlock() }
            guard !cancelled else { return }
            hasher.update(data: data)
            count += Int64(data.count)
        }
        func install(_ id: PHAssetResourceDataRequestID) {
            lock.lock(); if !finished { request = id }; let stop = cancelled && !finished; lock.unlock()
            if stop { PHAssetResourceManager.default().cancelDataRequest(id) }
        }
        func cancel() {
            lock.lock(); cancelled = true; let id = request; lock.unlock()
            if let id { PHAssetResourceManager.default().cancelDataRequest(id) }
        }
        func finish(error: Error?) -> String? {
            lock.lock(); defer { lock.unlock() }
            request = nil
            finished = true
            guard error == nil, !cancelled, count > 0 else { return nil }
            let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            return "\(count):" + digest
        }
    }
    private static func digest(_ resource: PHAssetResource) async -> String? {
        let state = DigestAccumulator()
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                let options = PHAssetResourceRequestOptions()
                options.isNetworkAccessAllowed = false
                let request = PHAssetResourceManager.default().requestData(for: resource, options: options, dataReceivedHandler: { data in
                    state.append(data)
                }, completionHandler: { error in
                    continuation.resume(returning: state.finish(error: error))
                })
                state.install(request)
            }
        }, onCancel: { state.cancel() })
    }
    static func verify(_ assets: [PHAsset], into initial: SmartResults, depth: ScanDepth, progress: @escaping (Double) async -> Void) async -> SmartResults {
        var result = initial
        var candidates: [MetadataKey: [Candidate]] = [:]
        let suspected = initial.duplicates.union(initial.duplicateVideos)
        for asset in assets {
            if Task.isCancelled { return result }
            if !depth.isDetailed && !suspected.contains(asset.localIdentifier) { continue }
            guard !asset.mediaSubtypes.contains(.photoLive) else { continue }
            let resources = PHAssetResource.assetResources(for: asset)
            let video = asset.mediaType == .video
            guard resources.count == 1, let resource = resources.first,
                  resource.type == (video ? .video : .photo),
                  UTType(resource.uniformTypeIdentifier)?.conforms(to: .rawImage) != true else { continue }
            let duration = video ? Int64((asset.duration * 1000).rounded()) : 0
            let key = MetadataKey(kind: asset.mediaType.rawValue, width: asset.pixelWidth, height: asset.pixelHeight, durationBucket: duration, uti: resource.uniformTypeIdentifier)
            candidates[key, default: []].append(Candidate(id: asset.localIdentifier, video: video, resource: resource))
        }
        let groups = candidates.values.filter { $0.count > 1 }
        let count = groups.reduce(0) { $0 + $1.count }
        var processed = 0
        for group in groups {
            var matches: [String: [Candidate]] = [:]
            for candidate in group {
                if Task.isCancelled { return result }
                if let hash = await digest(candidate.resource) {
                    result.verifiedResourceCount += 1
                    matches[hash, default: []].append(candidate)
                } else { result.verificationUnavailable += 1 }
                processed += 1
                if processed % 8 == 0 || processed == count { await progress(Double(processed) / Double(max(1, count))) }
            }
            for (hash, identical) in matches where identical.count > 1 {
                let key = (identical[0].video ? "video:" : "photo:") + hash
                for candidate in identical {
                    if candidate.video { result.verifiedVideos.insert(candidate.id) }
                    else { result.verifiedPhotos.insert(candidate.id) }
                    result.verifiedGroups[candidate.id] = key
                    if let byteString = hash.split(separator: ":").first, let bytes = Int64(byteString) { result.verifiedBytes[candidate.id] = bytes }
                }
            }
        }
        await progress(1)
        return result
    }
}
