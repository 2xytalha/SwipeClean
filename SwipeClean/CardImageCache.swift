import Photos
import UIKit

/// Small rolling preview buffer. Never stores originals or writes media to disk.
/// All requests, callbacks and mutations are serialized on the main actor.
@MainActor
final class CardImageCache {
    static let shared = CardImageCache()
    static let target = CGSize(width: 864, height: 1152)
    private let manager = PHImageManager.default()
    private struct Key: Hashable {
        let revision: String
        let network: Bool
    }
    private struct Item {
        let key: Key
        let asset: PHAsset
    }
    private struct Listener {
        let item: Item
        var callback: ((UIImage?) -> Void)?
    }
    private struct Flight {
        let token: UUID
        let request: PHImageRequestID
        let deadline: Task<Void, Never>
    }
    private var window: [Item] = []
    private var listeners: [UUID: Listener] = [:]
    private var flights: [Key: Flight] = [:]
    private var failed = Set<Key>()
    private var images: [Key: UIImage] = [:]
    private let maximumBytes = 64 * 1024 * 1024
    private var maximumFlights: Int { ProcessInfo.processInfo.isLowPowerModeEnabled ? 2 : 5 }
    private var capacity: Int { ProcessInfo.processInfo.isLowPowerModeEnabled ? 4 : 16 }
    private var hits = 0
    private var misses = 0
    private var timeouts = 0
    private var peakListeners = 0
    private var retiredListeners = 0
    private var memoryTrims = 0
    private var completedRequests = 0
    private var evicted = Set<Key>()

    static func revisionKey(_ asset: PHAsset) -> String {
        "\(asset.localIdentifier)|\(asset.modificationDate?.timeIntervalSinceReferenceDate ?? -1)|\(asset.pixelWidth)x\(asset.pixelHeight)|\(asset.duration)"
    }
    static func options(allowNetwork: Bool = false) -> PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = allowNetwork
        return options
    }
    private func item(_ asset: PHAsset, network: Bool) -> Item {
        Item(key: Key(revision: Self.revisionKey(asset), network: network), asset: asset)
    }
    func preheat(_ assets: [PHAsset], allowNetwork: Bool = false) {
        let next = assets.prefix(capacity).map { item($0, network: allowNetwork) }
        let changed = next.map(\.key) != window.map(\.key)
        window = next
        if changed {
            evicted.removeAll(keepingCapacity: true)
            if !next.isEmpty {
                let wantedRevisions = Set(next.map { $0.key.revision })
                let obsolete = listeners.filter { !wantedRevisions.contains($0.value.item.key.revision) }.map(\.key)
                retiredListeners += obsolete.count
                for id in obsolete { listeners.removeValue(forKey: id) }
            }
        }
        prune()
        pump()
    }
    func cachedPreview(_ asset: PHAsset, allowNetwork: Bool) -> UIImage? {
        images[item(asset, network: allowNetwork).key]
    }
    @discardableResult
    func observe(_ asset: PHAsset, allowNetwork: Bool, completion: @escaping (UIImage?) -> Void) -> UUID {
        let entry = item(asset, network: allowNetwork)
        let id = UUID()
        listeners[id] = Listener(item: entry, callback: completion)
        peakListeners = max(peakListeners, listeners.count)
        if let image = images[entry.key] {
            hits += 1
            listeners[id]?.callback = nil
            completion(image)
        } else {
            misses += 1
            evicted.remove(entry.key)
            failed.remove(entry.key) // explicit visible retry after a failed prefetch
            // Give the visible card priority over speculative work.
            if flights[entry.key] == nil && flights.count >= maximumFlights,
               let victim = window.reversed().first(where: { candidate in
                   flights[candidate.key] != nil && !listeners.values.contains(where: { $0.item.key == candidate.key })
               }) {
                cancel(victim.key)
            }
            pump()
        }
        return id
    }
    func removeObserver(_ id: UUID) {
        listeners.removeValue(forKey: id)
        prune()
        pump()
    }
    func trimForMemoryPressure() {
        memoryTrims += 1
        window = Array(window.prefix(2))
        evicted.removeAll()
        prune()
    }
    func report() -> String {
        let bytes = images.values.reduce(0) { $0 + byteCost($1) }
        return "Dustlet swipe diagnostics\nBuffer: \(images.count)/\(window.count)\nDecoded: \(bytes / 1_048_576) MiB\nRequests: \(flights.count) active, \(completedRequests) completed\nCache hits: \(hits), misses: \(misses)\nListeners: \(listeners.count), peak: \(peakListeners), retired: \(retiredListeners)\nUnavailable: \(failed.count), evicted: \(evicted.count), timeouts: \(timeouts), memory warnings: \(memoryTrims)\n" + SwipeFrameMetrics.shared.report
    }
    private var prioritized: [Item] {
        var seen = Set<Key>()
        let visible = listeners.values.map(\.item)
        let visibleKeys = Set(visible.map(\.key))
        let ordered = window.filter { visibleKeys.contains($0.key) } + visible + window
        return ordered.filter { seen.insert($0.key).inserted }
    }
    private func cancel(_ key: Key) {
        if let flight = flights.removeValue(forKey: key) { flight.deadline.cancel(); manager.cancelImageRequest(flight.request) }
    }
    private func prune() {
        let wanted = Set(prioritized.map(\.key))
        for key in Array(flights.keys) where !wanted.contains(key) { cancel(key) }
        images = images.filter { wanted.contains($0.key) }
        failed.formIntersection(wanted)
        evicted.formIntersection(wanted)
    }
    private func byteCost(_ image: UIImage) -> Int {
        if let cg = image.cgImage { return cg.bytesPerRow * cg.height }
        return Int(image.size.width * image.scale * image.size.height * image.scale * 4)
    }
    private func store(_ image: UIImage, for key: Key) {
        images[key] = image
        var total = images.values.reduce(0) { $0 + byteCost($1) }
        let visible = Set(listeners.values.map { $0.item.key })
        // Keep the closest cards; a far-away completion must not evict a nearer card.
        for entry in prioritized.reversed() where total > maximumBytes {
            guard !visible.contains(entry.key), let removed = images.removeValue(forKey: entry.key) else { continue }
            total -= byteCost(removed)
            evicted.insert(entry.key)
        }
    }
    private func finish(_ key: Key, token: UUID, image: UIImage?) {
        guard flights[key]?.token == token else { return }
        flights.removeValue(forKey: key)?.deadline.cancel()
        completedRequests += 1
        if let image { store(image, for: key) } else { failed.insert(key) }
        let matching = listeners.filter { $0.value.item.key == key }.map(\.key)
        let callbacks = matching.compactMap { listeners[$0]?.callback }
        for id in matching { listeners[id]?.callback = nil }
        for callback in callbacks { callback(image) }
        pump()
    }
    private func pump() {
        for entry in prioritized {
            if flights.count >= maximumFlights { break }
            guard images[entry.key] == nil, flights[entry.key] == nil, !failed.contains(entry.key), !evicted.contains(entry.key) else { continue }
            let options = Self.options(allowNetwork: entry.key.network)
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            let token = UUID()
            let request = manager.requestImage(for: entry.asset, targetSize: Self.target, contentMode: .aspectFit, options: options) { [weak self] image, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) == true
                let cancelled = (info?[PHImageCancelledKey] as? Bool) == true
                DispatchQueue.main.async {
                    guard let self, self.flights[entry.key]?.token == token else { return }
                    if degraded && !cancelled { return }
                    let result = cancelled ? nil : image
                    if let result {
                        result.prepareForDisplay { [weak self] decoded in
                            DispatchQueue.main.async { self?.finish(entry.key, token: token, image: decoded ?? result) }
                        }
                    } else { self.finish(entry.key, token: token, image: nil) }
                }
            }
            let deadline = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(12)) } catch { return }
                guard let self, self.flights[entry.key]?.token == token else { return }
                self.timeouts += 1
                self.manager.cancelImageRequest(request)
                self.finish(entry.key, token: token, image: nil)
            }
            flights[entry.key] = Flight(token: token, request: request, deadline: deadline)
        }
    }
}
