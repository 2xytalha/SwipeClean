import SwiftUI
import Photos

enum MediaFilter: String, CaseIterable, Identifiable {
    case all, photos, videos, screenshots
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .all: "All media"
        case .photos: "Photos"
        case .videos: "Videos"
        case .screenshots: "Screenshots"
        }
    }
    func matches(_ asset: PHAsset) -> Bool {
        switch self {
        case .all: true
        case .photos: asset.mediaType == .image
        case .videos: asset.mediaType == .video
        case .screenshots: asset.mediaSubtypes.contains(.photoScreenshot)
        }
    }
}

enum MediaOrder: String, CaseIterable, Identifiable {
    case newest, oldest, random
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .newest: "Newest first"
        case .oldest: "Oldest first"
        case .random: "Random order"
        }
    }
}

struct Decision: Codable {
    var id: String
    var delete: Bool
}

@MainActor
final class LibraryModel: ObservableObject {
    @Published var authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published private(set) var assets: [PHAsset] = []
    @Published private(set) var decisions: [Decision] = []
    @Published var filter: MediaFilter = .all { didSet { rebuildQueue() } }
    @Published var month: String? = nil { didSet { rebuildQueue() } }
    @Published var order: MediaOrder = .newest {
        didSet {
            UserDefaults.standard.set(order.rawValue, forKey: "SwipeClean.order")
            rebuildQueue()
        }
    }
    @Published var protectFavorites = true { didSet { rebuildPending() } }
    @Published private(set) var filtered: [PHAsset] = []
    @Published private(set) var remaining: ArraySlice<PHAsset> = []
    @Published private(set) var pending: [PHAsset] = []
    @Published private(set) var months: [String] = []
    @Published private(set) var deleting = false
    @Published var error: String?
    @Published var deletedCount: Int? = nil

    private let key = "SwipeClean.decisions.v1"
    private var decisionIDs = Set<String>()
    private var assetByID: [String: PHAsset] = [:]
    private var monthByID: [String: String] = [:]
    private var randomRanks: [String: UInt64] = [:]
    private let saveQueue = DispatchQueue(label: "SwipeClean.save", qos: .utility)

    init() {
        order = MediaOrder(rawValue: UserDefaults.standard.string(forKey: "SwipeClean.order") ?? "") ?? .newest
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([Decision].self, from: data) {
            decisions = saved
            reindex()
        }
        reload()
    }

    var authorized: Bool { authorization == .authorized || authorization == .limited }
    var reviewedCount: Int { filtered.count - remaining.count }
    var upcoming: [PHAsset] { Array(remaining.prefix(4)) }

    private func rebuildQueue() {
        let matches = assets.filter { filter.matches($0) &&
            (month == nil || monthByID[$0.localIdentifier] == month) }
        switch order {
        case .newest: filtered = matches
        case .oldest: filtered = Array(matches.reversed())
        case .random:
            filtered = matches.sorted {
                (randomRanks[$0.localIdentifier] ?? 0) < (randomRanks[$1.localIdentifier] ?? 0)
            }
        }
        remaining = ArraySlice(filtered.filter { !decisionIDs.contains($0.localIdentifier) })
    }

    private func rebuildPending() {
        pending = decisions.compactMap { decision in
            guard decision.delete, let asset = assetByID[decision.id],
                  !protectFavorites || !asset.isFavorite else { return nil }
            return asset
        }
    }

    func monthKey(_ asset: PHAsset) -> String? {
        guard let date = asset.creationDate else { return nil }
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        guard let y = c.year, let m = c.month else { return nil }
        return String(format: "%04d-%02d", y, m)
    }
    func monthLabel(_ key: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM"
        guard let date = parser.date(from: key) else { return key }
        let display = DateFormatter()
        display.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return display.string(from: date)
    }
    func requestAccess() async {
        authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        reload()
    }
    func reload() {
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard authorized else {
            assets = []; assetByID = [:]; monthByID = [:]; months = []
            rebuildQueue(); rebuildPending(); return
        }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d",
                                        PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        let result = PHAsset.fetchAssets(with: options)
        var items: [PHAsset] = []
        items.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in items.append(asset) }
        assets = items
        assetByID = Dictionary(uniqueKeysWithValues: items.map { ($0.localIdentifier, $0) })
        monthByID = Dictionary(uniqueKeysWithValues: items.compactMap { asset in
            monthKey(asset).map { (asset.localIdentifier, $0) }
        })
        months = Array(Set(monthByID.values)).sorted(by: >)
        randomRanks = Dictionary(uniqueKeysWithValues: items.map {
            ($0.localIdentifier, randomRanks[$0.localIdentifier] ?? UInt64.random(in: UInt64.min...UInt64.max))
        })
        if let month, !months.contains(month) { self.month = nil }
        rebuildQueue()
        rebuildPending()
    }
    func decide(_ asset: PHAsset, delete: Bool) {
        guard !deleting, remaining.first?.localIdentifier == asset.localIdentifier,
              !(delete && protectFavorites && asset.isFavorite) else { return }
        decisions.append(Decision(id: asset.localIdentifier, delete: delete))
        decisionIDs.insert(asset.localIdentifier)
        remaining = remaining.dropFirst()
        if delete { pending.append(asset) }
        persist()
    }
    func undo() {
        guard !deleting, !decisions.isEmpty else { return }
        decisions.removeLast()
        reindex()
        rebuildQueue()
        rebuildPending()
        persist()
    }
    func restore(_ asset: PHAsset) {
        guard !deleting else { return }
        decisions.removeAll { $0.id == asset.localIdentifier }
        reindex()
        rebuildQueue()
        rebuildPending()
        persist()
    }
    func clearProgress() {
        guard !deleting else { return }
        decisions.removeAll()
        reindex()
        rebuildQueue()
        rebuildPending()
        persist()
    }
    func deleteReviewed(_ ids: [String]) async {
        guard !deleting, authorized else { return }
        // Restrict deletion to the exact set displayed in the review screen.
        let reviewed = Set(ids)
        let eligible = Set(pending.map(\.localIdentifier)).intersection(reviewed)
        guard !eligible.isEmpty else { return }
        deleting = true
        defer { deleting = false }
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: Array(eligible), options: nil)
        var targets: [PHAsset] = []
        fetched.enumerateObjects { asset, _, _ in targets.append(asset) }
        if protectFavorites { targets.removeAll { $0.isFavorite } }
        guard !targets.isEmpty else { reload(); return }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(targets as NSArray)
            }
            let removed = Set(targets.map(\.localIdentifier))
            decisions.removeAll { removed.contains($0.id) }
            reindex()
            persist()
            reload()
            deletedCount = removed.count
        } catch {
            self.error = error.localizedDescription
            reload()
        }
    }
    private func reindex() {
        decisionIDs = Set(decisions.map(\.id))
    }
    func flushProgress() { saveQueue.sync {} }
    private func persist() {
        let snapshot = decisions
        let storageKey = key
        saveQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) {
                UserDefaults.standard.set(data, forKey: storageKey)
            }
        }
    }
}
