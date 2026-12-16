import Photos
import UIKit

@MainActor
final class CardImageCache {
    static let shared = CardImageCache()
    static let target = CGSize(width: 864, height: 1152)
    let manager = PHCachingImageManager()
    private var cached: [PHAsset] = []

    static func options(allowNetwork: Bool = false) -> PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = allowNetwork
        return options
    }

    // Keep speculative prefetch local even when visible iCloud previews are enabled.
    func preheat(_ assets: [PHAsset]) {
        let next = Set(assets.map(\.localIdentifier))
        let old = Set(cached.map(\.localIdentifier))
        let removed = cached.filter { !next.contains($0.localIdentifier) }
        let added = assets.filter { !old.contains($0.localIdentifier) }
        if !removed.isEmpty {
            manager.stopCachingImages(for: removed, targetSize: Self.target, contentMode: .aspectFit, options: Self.options())
        }
        if !added.isEmpty {
            manager.startCachingImages(for: added, targetSize: Self.target, contentMode: .aspectFit, options: Self.options())
        }
        cached = assets
    }
}
