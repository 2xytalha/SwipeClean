import Photos
import UIKit

/// Small rolling preview buffer. Never stores originals or writes media to disk.
/// All requests, callbacks and mutations are serialized on the main actor.
@MainActor
final class CardImageCache {
    static let shared = CardImageCache()
    static let target = CGSize(width: 864, height: 1152)
    private let manager = PHCachingImageManager()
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
        let callback: (UIImage?) -> Void
    }
    private struct Flight {
        let token: UUID
        let request: PHImageRequestID
    }
    private var window: [Item] = []
    private var listeners: [UUID: Listener] = [:]
    private var flights: [Key: Flight] = [:]
    private var failed = Set<Key>()
    private var images: [Key: UIImage] = [:]
    private let maximumBytes = 40 * 1024 * 1024
    private let maximumFlights = 3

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
        let limit = ProcessInfo.processInfo.isLowPowerModeEnabled ? 4 : 10
        window = assets.prefix(limit).map { item($0, network: allowNetwork) }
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
        if let image = images[entry.key] {
            completion(image)
        } else {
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
        window = []
        prune()
    }
    private var prioritized: [Item] {
        var seen = Set<Key>()
        let visible = listeners.values.map(\.item)
        let visibleKeys = Set(visible.map(\.key))
        let ordered = window.filter { visibleKeys.contains($0.key) } + visible + window
        return ordered.filter { seen.insert($0.key).inserted }
    }
    private func cancel(_ key: Key) {
        if let flight = flights.removeValue(forKey: key) { manager.cancelImageRequest(flight.request) }
    }
    private func prune() {
        let wanted = Set(prioritized.map(\.key))
        for key in Array(flights.keys) where !wanted.contains(key) { cancel(key) }
        images = images.filter { wanted.contains($0.key) }
        failed.formIntersection(wanted)
    }
    private func byteCost(_ image: UIImage) -> Int {
        if let cg = image.cgImage { return cg.bytesPerRow * cg.height }
        return Int(image.size.width * image.scale * image.size.height * image.scale * 4)
    }
    private func store(_ image: UIImage, for key: Key) {
        images[key] = image
        var total = images.values.reduce(0) { $0 + byteCost($1) }
        let visible = Set(listeners.values.map { $0.item.key })
        for entry in prioritized.reversed() where total > maximumBytes {
            guard !visible.contains(entry.key), entry.key != key, let removed = images.removeValue(forKey: entry.key) else { continue }
            total -= byteCost(removed)
            failed.insert(entry.key) // do not immediately refill an evicted slot
        }
        if total > maximumBytes && !visible.contains(key) {
            images.removeValue(forKey: key)
            failed.insert(key)
        }
    }
    private func finish(_ key: Key, token: UUID, image: UIImage?) {
        guard flights[key]?.token == token else { return }
        flights.removeValue(forKey: key)
        if let image { store(image, for: key) } else { failed.insert(key) }
        let callbacks = listeners.values.filter { $0.item.key == key }.map(\.callback)
        for callback in callbacks { callback(image) }
        pump()
    }
    private func pump() {
        for entry in prioritized {
            if flights.count >= maximumFlights { break }
            guard images[entry.key] == nil, flights[entry.key] == nil, !failed.contains(entry.key) else { continue }
            let options = Self.options(allowNetwork: entry.key.network)
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            let token = UUID()
            let request = manager.requestImage(for: entry.asset, targetSize: Self.target, contentMode: .aspectFit, options: options) { [weak self] image, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) == true
                let cancelled = (info?[PHImageCancelledKey] as? Bool) == true
                DispatchQueue.main.async {
                    guard let self, self.flights[entry.key]?.token == token, !degraded else { return }
                    let result = cancelled ? nil : image
                    if let result {
                        result.prepareForDisplay { [weak self] decoded in
                            DispatchQueue.main.async { self?.finish(entry.key, token: token, image: decoded ?? result) }
                        }
                    } else { self.finish(entry.key, token: token, image: nil) }
                }
            }
            flights[entry.key] = Flight(token: token, request: request)
        }
    }
}
