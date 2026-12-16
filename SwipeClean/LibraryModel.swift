import SwiftUI
import Photos

enum MediaFilter: String, CaseIterable, Identifiable {
    case all, photos, videos, screenshots, recordings, similar, duplicates, blurry, dark, overexposed, bestShots, editedSimilar, accidental, raw, livePhotos, bursts, closedEyes, similarVideos, duplicateVideos, verifiedPhotos, verifiedVideos, personal, large
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .all: "All media"
        case .photos: "Photos"
        case .videos: "Videos"
        case .screenshots: "Screenshots"
        case .recordings: "Screen recordings"
        case .similar: "Similar photos"
        case .duplicates: "Possible duplicates"
        case .blurry: "Blurry photos"
        case .dark: "Dark photos"
        case .overexposed: "Overexposed photos"
        case .bestShots: "Recommended shots"
        case .editedSimilar: "Possible edited copies"
        case .accidental: "Possible accidental shots"
        case .raw: "RAW photos"
        case .livePhotos: "Live Photos"
        case .bursts: "Burst photos"
        case .closedEyes: "Possible closed eyes"
        case .similarVideos: "Similar videos"
        case .duplicateVideos: "Possible duplicate videos"
        case .verifiedPhotos: "Verified duplicate photos"
        case .verifiedVideos: "Verified duplicate videos"
        case .personal: "Personal review"
        case .large: "Large files"
        }
    }
    var requiresDetailedScan: Bool { self == .closedEyes || self == .editedSimilar }
    var requiresScan: Bool {
        switch self {
        case .similar, .duplicates, .blurry, .dark, .overexposed, .bestShots, .editedSimilar, .accidental, .raw, .closedEyes, .similarVideos, .duplicateVideos, .verifiedPhotos, .verifiedVideos: true
        default: false
        }
    }
    func matches(_ asset: PHAsset) -> Bool {
        switch self {
        case .all: true
        case .personal: false
        case .photos: asset.mediaType == .image
        case .videos: asset.mediaType == .video
        case .screenshots: asset.mediaSubtypes.contains(.photoScreenshot)
        case .recordings: asset.mediaSubtypes.contains(.videoScreenRecording)
        case .large: MediaSizing.estimate(asset) >= 50_000_000
        case .livePhotos: asset.mediaSubtypes.contains(.photoLive)
        case .bursts: asset.burstIdentifier != nil || asset.representsBurst
        case .similar, .duplicates, .blurry, .dark, .overexposed, .bestShots, .editedSimilar, .accidental, .raw, .closedEyes, .similarVideos, .duplicateVideos, .verifiedPhotos, .verifiedVideos: false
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
    var revision: ReviewRevision? = nil
    var keeperID: String? = nil
    var knownBytes: Int64? = nil
}

private final class LibraryChangeObserver: NSObject, PHPhotoLibraryChangeObserver {
    let callback: () -> Void
    init(callback: @escaping () -> Void) { self.callback = callback; super.init(); PHPhotoLibrary.shared().register(self) }
    func photoLibraryDidChange(_ changeInstance: PHChange) { callback() }
    deinit { PHPhotoLibrary.shared().unregisterChangeObserver(self) }
}

@MainActor
final class LibraryModel: ObservableObject {
    let intelligence = PersonalIntelligence()
    private var personalIDs: [String: Int] = [:]
    @Published var albumID: String? { didSet { rebuildQueue() } }
    @Published private(set) var albums: [AlbumEntry] = []
    @Published private(set) var scanResults = SmartResults()
    @Published private(set) var scanProgress: Double? = nil
    @Published private(set) var scanFinished = false
    @Published private(set) var completedDepth: ScanDepth?
    @Published private(set) var activeDepth: ScanDepth = .quick
    @Published private(set) var scanNeedsRefresh = false
    private var categoryCounts: [MediaFilter: Int] = [:]
    @Published private(set) var lastScanDate: Date?
    private var scannedRevisions: [String: AssetRevision] = [:]
    @Published private(set) var scanStage: ScanStage = .photos
    @Published private(set) var scanCancelled = false
    enum ScanStage: String { case photos, videos, verifying }
    @Published private(set) var favoriteOverrides: [String: Bool] = [:]
    @Published private(set) var favoriteBusy = false
    @Published private(set) var deletionHistory: [CleanupRecord] = []
    private var albumMembers: Set<String> = []
    private var scanTask: Task<Void, Never>?
    private var observer: LibraryChangeObserver?
    @Published private(set) var refreshedReviewCount = 0
    private var keeperIDs = Set<String>()
    private var markedIDs = Set<String>()
    private var verifiedMembers: [String: [String]] = [:]
    private var visualMembers: [String: [String]] = [:]
    private var burstMembers: [String: [String]] = [:]
    private var persistenceTask: Task<Void, Never>?
    private var decisionByID: [String: Decision] = [:]
    @Published var authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published private(set) var assets: [PHAsset] = []
    @Published private(set) var decisions: [Decision] = []
    @Published var filter: MediaFilter = .all { didSet { if filter != .bursts { burstID = nil }; if filter != .personal { personalIDs = [:] }; rebuildQueue() } }
    @Published private(set) var burstID: String?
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
        if let data = UserDefaults.standard.data(forKey: "SwipeClean.history"), let saved = try? JSONDecoder().decode([CleanupRecord].self, from: data) { deletionHistory = saved }
        restoreScanCache()
        reload()
        observer = LibraryChangeObserver { [weak self] in
            Task { @MainActor in
                guard let self, !self.deleting else { return }
                self.reload()
            }
        }
    }

    var authorized: Bool { authorization == .authorized || authorization == .limited }
    var reviewedCount: Int { filtered.count - remaining.count }
    var upcoming: [PHAsset] { Array(remaining.prefix(10)) }

    func matches(_ asset: PHAsset, _ category: MediaFilter) -> Bool {
        switch category {
        case .similar: scanResults.similar.contains(asset.localIdentifier)
        case .duplicates: scanResults.duplicates.contains(asset.localIdentifier)
        case .blurry: scanResults.blurry.contains(asset.localIdentifier)
        case .dark: scanResults.dark.contains(asset.localIdentifier)
        case .overexposed: scanResults.overexposed.contains(asset.localIdentifier)
        case .bestShots: scanResults.bestShots.contains(asset.localIdentifier)
        case .editedSimilar: scanResults.editedSimilar.contains(asset.localIdentifier)
        case .accidental: scanResults.accidental.contains(asset.localIdentifier)
        case .raw: scanResults.raw.contains(asset.localIdentifier)
        case .closedEyes: scanResults.closedEyes.contains(asset.localIdentifier)
        case .similarVideos: scanResults.similarVideos.contains(asset.localIdentifier)
        case .duplicateVideos: scanResults.duplicateVideos.contains(asset.localIdentifier)
        case .verifiedPhotos: scanResults.verifiedPhotos.contains(asset.localIdentifier)
        case .verifiedVideos: scanResults.verifiedVideos.contains(asset.localIdentifier)
        case .personal: personalIDs[asset.localIdentifier] != nil && !favorite(asset)
        default: category.matches(asset)
        }
    }
    func count(_ category: MediaFilter) -> Int {
        if category == .personal { return assets.lazy.filter { self.matches($0, category) }.count }
        return categoryCounts[category] ?? 0
    }
    private func refreshCategoryCounts() {
        categoryCounts = Dictionary(uniqueKeysWithValues: MediaFilter.allCases.filter { $0 != .personal }.map { category in
            (category, assets.lazy.filter { self.matches($0, category) }.count)
        })
    }
    private(set) var keptCount = 0
    private(set) var totalReviewed = 0
    var totalDeleted: Int { deletionHistory.reduce(0) { $0 + $1.count } }
    var estimatedDeletedBytes: Int64 { deletionHistory.reduce(0) { $0 + $1.estimatedBytes } }
    private(set) var estimatedPendingBytes: Int64 = 0
    private var estimatedPendingCount = 0
    var hasEstimatedPendingBytes: Bool { estimatedPendingCount > 0 }
    private func refreshReviewTotals() {
        totalReviewed = 0; keptCount = 0
        for decision in decisions where assetByID[decision.id] != nil {
            totalReviewed += 1
            if !decision.delete { keptCount += 1 }
        }
    }
    func favorite(_ asset: PHAsset) -> Bool { favoriteOverrides[asset.localIdentifier] ?? asset.isFavorite }
    func changeFavorite(_ asset: PHAsset, to value: Bool) async {
        guard !favoriteBusy, authorized, favorite(asset) != value else { return }
        favoriteBusy = true
        defer { favoriteBusy = false }
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest(for: asset).isFavorite = value }
            favoriteOverrides[asset.localIdentifier] = value
            // Favoriting must not cancel the shared scan.
            reload()
        } catch { self.error = error.localizedDescription }
    }
    func select(_ category: MediaFilter, month: String? = nil, album: String? = nil, burst: String? = nil) {
        burstID = burst
        albumMembers = []
        if let album, let collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [album], options: nil).firstObject {
            let albumOptions = PHFetchOptions(); albumOptions.includeAllBurstAssets = true
            PHAsset.fetchAssets(in: collection, options: albumOptions).enumerateObjects { item, _, _ in self.albumMembers.insert(item.localIdentifier) }
        }
        albumID = album
        self.month = month
        filter = category
    }
    func selectPersonal(_ assets: [PHAsset]) {
        guard authorized else { return }
        personalIDs = [:]
        for (index, asset) in assets.enumerated() where !favorite(asset) {
            if personalIDs[asset.localIdentifier] == nil { personalIDs[asset.localIdentifier] = index }
        }
        select(.personal)
    }
    private struct AssetRevision: Codable, Equatable {
        let id: String
        let modified: Date?
        let width: Int
        let height: Int
        let duration: Double
    }
    private func revisions(_ items: [PHAsset]) -> [AssetRevision] {
        items.map { AssetRevision(id: $0.localIdentifier, modified: $0.modificationDate, width: $0.pixelWidth, height: $0.pixelHeight, duration: $0.duration) }
    }
    private struct ScanCache: Codable {
        let version: Int
        let depth: ScanDepth
        let date: Date
        let revisions: [String: AssetRevision]
        let results: SmartResults
    }
    private static var scanCacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DustletScan", isDirectory: true).appendingPathComponent("results-v2.json")
    }
    private func restoreScanCache() {
        guard authorized else { return }
        guard let data = try? Data(contentsOf: Self.scanCacheURL),
              let cached = try? JSONDecoder().decode(ScanCache.self, from: data), cached.version == 2 else { return }
        completedDepth = cached.depth
        scanResults = cached.results
        scannedRevisions = cached.revisions
        lastScanDate = cached.date
        scanFinished = true
    }
    private func saveScanCache() {
        guard scanFinished, let depth = completedDepth, let date = lastScanDate else { return }
        let cache = ScanCache(version: 2, depth: depth, date: date, revisions: scannedRevisions, results: scanResults)
        let url = Self.scanCacheURL
        saveQueue.async {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(cache).write(to: url, options: [.atomic, .completeFileProtection])
                var directory = url.deletingLastPathComponent()
                var values = URLResourceValues(); values.isExcludedFromBackup = true
                try? directory.setResourceValues(values)
            } catch { /* Cache is optional; review decisions are stored separately. */ }
        }
    }
    private func discardScanCache() {
        let url = Self.scanCacheURL
        saveQueue.async {
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent().appendingPathComponent("results-v1.json"))
        }
    }
    func cancelScan() {
        guard let task = scanTask else { return }
        scanCancelled = true
        task.cancel()
    }
    func ensureScan() {
        guard !scanFinished, scanTask == nil, !scanCancelled else { return }
        startScan()
    }
    func resultsReady(_ category: MediaFilter) -> Bool {
        !category.requiresScan || (scanFinished && (!category.requiresDetailedScan || completedDepth == .detailed))
    }
    func startScan(depth: ScanDepth = .quick) {
        guard authorized, scanTask == nil else { return }
        activeDepth = depth
        scanProgress = 0
        // Preserve valid previous results until a new scan completes.
        scanCancelled = false
        scanStage = .photos
        let snapshot = assets
        let revision = Dictionary(uniqueKeysWithValues: revisions(snapshot).map { ($0.id, $0) })
        let images = snapshot.filter { $0.mediaType == .image }
        let videos = snapshot.filter { $0.mediaType == .video }
        scanTask = Task {
            let worker = Task.detached(priority: .utility) {
                let photos = await SmartScanner.analyze(images, depth: depth) { progress in
                    await MainActor.run { if !self.scanCancelled { self.scanProgress = progress * 0.45 } }
                }
                if Task.isCancelled { return photos }
                await MainActor.run { self.scanStage = .videos }
                let videoResults = await VideoSimilarity.scan(videos, into: photos, depth: depth) { progress in
                    await MainActor.run { if !self.scanCancelled { self.scanProgress = 0.45 + progress * 0.30 } }
                }
                if Task.isCancelled { return videoResults }
                await MainActor.run { self.scanStage = .verifying }
                return await ExactMediaVerifier.verify(snapshot, into: videoResults, depth: depth) { progress in
                    await MainActor.run { if !self.scanCancelled { self.scanProgress = 0.75 + progress * 0.25 } }
                }
            }
            let result = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
            let cancelled = Task.isCancelled
            if !cancelled && authorized {
                let current = Dictionary(uniqueKeysWithValues: revisions(assets).map { ($0.id, $0) })
                let unchanged = Set(revision.compactMap { id, value in current[id] == value ? id : nil })
                scanResults = result.restricted(to: unchanged)
                scannedRevisions = revision.filter { unchanged.contains($0.key) }
                scanNeedsRefresh = current != scannedRevisions
                scanFinished = true
                completedDepth = depth
                lastScanDate = Date()
                refreshGroupIndex()
                reconcileScannedGroups()
                refreshCategoryCounts()
                saveScanCache()
            }
            scanProgress = nil
            scanTask = nil
            rebuildQueue(); rebuildPending()
        }
    }
    // If normal swiping marked every member before analysis completed, return one
    // to the review queue and persist a keeper constraint for the other marks.
    private func reconcileScannedGroups() {
        var marked = Set(decisions.filter(\.delete).map(\.id))
        var returned = Set<String>()
        let index = Dictionary(decisions.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { _, last in last })
        let verified = Dictionary(grouping: scanResults.verifiedGroups.keys, by: { scanResults.verifiedGroups[$0] ?? $0 }).values.map { $0.sorted() }
        let visual = Dictionary(grouping: scanResults.groupByID.keys, by: { scanResults.groupByID[$0] ?? $0 }).values.map { $0.sorted() }
        var changed = false
        for group in verified + visual where group.count > 1 {
            let available = group.filter { assetByID[$0] != nil }
            guard available.count > 1, available.contains(where: { marked.contains($0) }) else { continue }
            let keeper = available.first(where: { !marked.contains($0) }) ?? available[0]
            if marked.remove(keeper) != nil { returned.insert(keeper); changed = true }
            for id in available where marked.contains(id) {
                guard let i = index[id], decisions[i].keeperID == nil else { continue }
                decisions[i].keeperID = keeper
                changed = true
            }
        }
        if !returned.isEmpty {
            for id in returned { intelligence.remove(id) }
            decisions.removeAll { returned.contains($0.id) && $0.delete }
            refreshedReviewCount += returned.count
        }
        if changed { reindex(); persist() }
    }
    private func rebuildQueue() {
        let matches = assets.filter { self.matches($0, filter) &&
            (month == nil || monthByID[$0.localIdentifier] == month) &&
            (albumID == nil || albumMembers.contains($0.localIdentifier)) &&
            (burstID == nil || $0.burstIdentifier == burstID) }
        switch order {
        case .newest: filtered = matches
        case .oldest: filtered = Array(matches.reversed())
        case .random:
            filtered = matches.sorted {
                (randomRanks[$0.localIdentifier] ?? 0) < (randomRanks[$1.localIdentifier] ?? 0)
            }
        }
        if filter == .personal {
            filtered.sort { (personalIDs[$0.localIdentifier] ?? Int.max) < (personalIDs[$1.localIdentifier] ?? Int.max) }
        }
        if filter == .verifiedPhotos || filter == .verifiedVideos {
            filtered.sort { a, b in
                let ag = scanResults.verifiedGroups[a.localIdentifier] ?? a.localIdentifier
                let bg = scanResults.verifiedGroups[b.localIdentifier] ?? b.localIdentifier
                if ag != bg { return ag < bg }
                if favorite(a) != favorite(b) { return favorite(a) }
                return a.localIdentifier < b.localIdentifier
            }
        }
        if filter == .similar || filter == .bestShots || filter == .editedSimilar {
            let positions = Dictionary(uniqueKeysWithValues: filtered.enumerated().map { ($0.element.localIdentifier, $0.offset) })
            var first: [String: Int] = [:]
            for asset in filtered { let id = asset.localIdentifier; let group = scanResults.groupByID[id] ?? id; first[group] = min(first[group] ?? Int.max, positions[id] ?? 0) }
            filtered.sort { a, b in
                let ag = scanResults.groupByID[a.localIdentifier] ?? a.localIdentifier
                let bg = scanResults.groupByID[b.localIdentifier] ?? b.localIdentifier
                if ag != bg { return (first[ag] ?? 0) < (first[bg] ?? 0) }
                let ab = scanResults.bestShots.contains(a.localIdentifier), bb = scanResults.bestShots.contains(b.localIdentifier)
                if ab != bb { return ab }
                return (positions[a.localIdentifier] ?? 0) < (positions[b.localIdentifier] ?? 0)
            }
        }
        remaining = ArraySlice(filtered.filter { !decisionIDs.contains($0.localIdentifier) })
    }

    private func reviewRevision(_ asset: PHAsset) -> ReviewRevision {
        ReviewRevision(modified: asset.modificationDate, width: asset.pixelWidth, height: asset.pixelHeight, duration: asset.duration, favorite: favorite(asset))
    }
    private func revalidateReview() {
        let invalid = decisions.filter { decision in
            guard decision.delete, let asset = assetByID[decision.id] else { return false }
            return decision.revision != reviewRevision(asset)
        }
        guard !invalid.isEmpty else { return }
        let ids = Set(invalid.map(\.id))
        for id in ids { intelligence.remove(id) }
        decisions.removeAll { ids.contains($0.id) }
        refreshedReviewCount += ids.count
        reindex(); persist()
    }
    func acknowledgeRefreshedReview() { refreshedReviewCount = 0 }
    func canMark(_ asset: PHAsset) -> Bool {
        guard authorized, !deleting, asset.canPerform(.delete), !keeperIDs.contains(asset.localIdentifier), !(protectFavorites && favorite(asset)) else { return false }
        if let members = protectedGroup(asset), ReviewSafety.keeper(for: [asset.localIdentifier], members: members, alreadyMarked: markedIDs) == nil { return false }
        return true
    }
    private func refreshGroupIndex() {
        verifiedMembers = Dictionary(grouping: scanResults.verifiedGroups.keys.sorted(), by: { scanResults.verifiedGroups[$0] ?? $0 })
        visualMembers = Dictionary(grouping: scanResults.groupByID.keys.sorted(), by: { scanResults.groupByID[$0] ?? $0 })
        burstMembers = Dictionary(grouping: assets.filter { $0.burstIdentifier != nil }, by: { $0.burstIdentifier ?? "" }).mapValues { $0.map(\.localIdentifier) }
    }
    private func protectedGroup(_ asset: PHAsset) -> [String]? {
        if let id = scanResults.verifiedGroups[asset.localIdentifier], let members = verifiedMembers[id], members.count > 1 { return members }
        if let id = asset.burstIdentifier, let members = burstMembers[id], members.count > 1 { return members }
        if let id = scanResults.groupByID[asset.localIdentifier], let members = visualMembers[id], members.count > 1 { return members }
        return nil
    }
    private func markDecision(_ asset: PHAsset, keeper: String?) -> Decision {
        Decision(id: asset.localIdentifier, delete: true, revision: reviewRevision(asset), keeperID: keeper, knownBytes: scanResults.verifiedBytes[asset.localIdentifier])
    }
    private func rebuildPending() {
        refreshReviewTotals()
        pending = decisions.compactMap { decision in
            guard decision.delete, let asset = assetByID[decision.id],
                  decision.revision == reviewRevision(asset), asset.canPerform(.delete),
                  !protectFavorites || !favorite(asset) else { return nil }
            return asset
        }
        estimatedPendingBytes = 0; estimatedPendingCount = 0
        for asset in pending {
            if let bytes = decisionByID[asset.localIdentifier]?.knownBytes { estimatedPendingBytes += bytes }
            else { estimatedPendingBytes += MediaSizing.estimate(asset); estimatedPendingCount += 1 }
        }
    }

    func monthKey(_ asset: PHAsset) -> String? {
        guard let date = asset.creationDate else { return nil }
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        guard let y = c.year, let m = c.month else { return nil }
        return String(format: "%04d-%02d", y, m)
    }
    func monthLabel(_ key: String, locale: Locale = .current) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM"
        guard let date = parser.date(from: key) else { return key }
        let display = DateFormatter()
        display.locale = locale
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
            cancelScan()
            assets = []; assetByID = [:]; monthByID = [:]; months = []; albums = []
            scanFinished = false; completedDepth = nil; scanNeedsRefresh = false; lastScanDate = nil; scannedRevisions = [:]; scanResults = SmartResults()
            discardScanCache()
            categoryCounts = [:]
            refreshGroupIndex()
            rebuildQueue(); rebuildPending(); return
        }
        let options = PHFetchOptions()
        options.includeAllBurstAssets = true
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d",
                                        PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        let result = PHAsset.fetchAssets(with: options)
        var items: [PHAsset] = []
        items.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in items.append(asset) }
        let changed = revisions(assets) != revisions(items)
        assets = items
        if scanFinished && (changed || assets.isEmpty) {
            let current = Dictionary(uniqueKeysWithValues: revisions(items).map { ($0.id, $0) })
            let unchanged = Set(scannedRevisions.compactMap { id, value in current[id] == value ? id : nil })
            scanResults = scanResults.restricted(to: unchanged)
            scannedRevisions = scannedRevisions.filter { unchanged.contains($0.key) }
            scanNeedsRefresh = current != scannedRevisions
            saveScanCache()
        }
        favoriteOverrides = [:]
        var userAlbums: [AlbumEntry] = []
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil).enumerateObjects { collection, _, _ in
            userAlbums.append(AlbumEntry(id: collection.localIdentifier, title: collection.localizedTitle ?? "Album"))
        }
        albums = userAlbums.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        assetByID = Dictionary(uniqueKeysWithValues: items.map { ($0.localIdentifier, $0) })
        monthByID = Dictionary(uniqueKeysWithValues: items.compactMap { asset in
            monthKey(asset).map { (asset.localIdentifier, $0) }
        })
        months = Array(Set(monthByID.values)).sorted(by: >)
        randomRanks = Dictionary(uniqueKeysWithValues: items.map {
            ($0.localIdentifier, randomRanks[$0.localIdentifier] ?? UInt64.random(in: UInt64.min...UInt64.max))
        })
        if let month, !months.contains(month) { self.month = nil }
        if let albumID {
            albumMembers = []
            if let collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumID], options: nil).firstObject {
                let albumOptions = PHFetchOptions(); albumOptions.includeAllBurstAssets = true
                PHAsset.fetchAssets(in: collection, options: albumOptions).enumerateObjects { item, _, _ in self.albumMembers.insert(item.localIdentifier) }
            } else { self.albumID = nil }
        }
        refreshGroupIndex()
        revalidateReview()
        if scanFinished && changed { reconcileScannedGroups() }
        if changed || categoryCounts.isEmpty { refreshCategoryCounts() }
        rebuildQueue()
        rebuildPending()
    }
    func groupCandidates(_ category: MediaFilter) -> [MediaReviewGroup] {
        guard authorized, !category.requiresScan || scanFinished else { return [] }
        let pool = assets.filter { self.matches($0, category) }
        let verified = category == .verifiedPhotos || category == .verifiedVideos
        let grouped = Dictionary(grouping: pool) { asset in
            if category == .bursts { return asset.burstIdentifier ?? asset.localIdentifier }
            if verified { return scanResults.verifiedGroups[asset.localIdentifier] ?? asset.localIdentifier }
            return scanResults.groupByID[asset.localIdentifier] ?? asset.localIdentifier
        }
        return grouped.filter { $0.value.count > 1 }.map { id, items in
            let ordered = items.sorted { a,b in
                if favorite(a) != favorite(b) { return favorite(a) }
                let ab = scanResults.bestShots.contains(a.localIdentifier) || a.representsBurst
                let bb = scanResults.bestShots.contains(b.localIdentifier) || b.representsBurst
                if ab != bb { return ab }
                return (a.creationDate ?? .distantPast) > (b.creationDate ?? .distantPast)
            }
            return MediaReviewGroup(id: id, assets: ordered)
        }.sorted { ($0.assets.first?.creationDate ?? .distantPast) > ($1.assets.first?.creationDate ?? .distantPast) }
    }
    func groupMark(_ ids: Set<String>, groupID: String, category: MediaFilter) -> Bool {
        guard authorized, !deleting, !ids.isEmpty else { return false }
        reload()
        guard authorized, category == .bursts || scanFinished,
              let group = groupCandidates(category).first(where: { $0.id == groupID }) else { return false }
        let marked = Set(decisions.filter(\.delete).map(\.id))
        let allowed = Set(group.assets.filter { !favorite($0) && !decisionIDs.contains($0.localIdentifier) && canMark($0) }.map(\.localIdentifier))
        guard ids.isSubset(of: allowed), let keeper = ReviewSafety.keeper(for: ids, members: group.assets.map(\.localIdentifier), alreadyMarked: marked) else { return false }
        for asset in group.assets where ids.contains(asset.localIdentifier) {
            decisions.append(markDecision(asset, keeper: keeper))
            intelligence.record(asset, delete: true)
        }
        reindex(); rebuildQueue(); rebuildPending(); persist()
        return true
    }
    func decide(_ asset: PHAsset, delete: Bool) {
        guard authorized, !deleting, remaining.first?.localIdentifier == asset.localIdentifier,
              !delete || canMark(asset) else { return }
        let keeper = delete ? protectedGroup(asset).flatMap { ReviewSafety.keeper(for: [asset.localIdentifier], members: $0, alreadyMarked: markedIDs) } : nil
        decisions.append(delete ? markDecision(asset, keeper: keeper) : Decision(id: asset.localIdentifier, delete: false))
        intelligence.record(asset, delete: delete)
        if let decision = decisions.last {
            decisionIDs.insert(decision.id); decisionByID[decision.id] = decision
            if decision.delete { markedIDs.insert(decision.id) }
            if let keeper = decision.keeperID { keeperIDs.insert(keeper) }
        }
        remaining = remaining.dropFirst()
        totalReviewed += 1
        if delete {
            if let bytes = decisionByID[asset.localIdentifier]?.knownBytes { estimatedPendingBytes += bytes }
            else { estimatedPendingBytes += MediaSizing.estimate(asset); estimatedPendingCount += 1 }
            pending.append(asset)
        } else { keptCount += 1 }
        persist()
    }
    func undo() {
        guard !deleting, !decisions.isEmpty else { return }
        if let last = decisions.last { intelligence.remove(last.id) }
        decisions.removeLast()
        reindex()
        rebuildQueue()
        rebuildPending()
        persist()
    }
    func restore(_ asset: PHAsset) {
        guard !deleting else { return }
        intelligence.remove(asset.localIdentifier)
        decisions.removeAll { $0.id == asset.localIdentifier }
        reindex()
        rebuildQueue()
        rebuildPending()
        persist()
    }
    func clearProgress() {
        guard !deleting else { return }
        for decision in decisions { intelligence.remove(decision.id) }
        decisions.removeAll()
        reindex()
        rebuildQueue()
        rebuildPending()
        persist()
    }
    func deleteReviewed(_ ids: [String]) async {
        guard !deleting else { return }
        guard scanProgress == nil else { error = AppLanguage.localized("Finish or cancel the scan before deleting marked media."); return }
        deletedCount = nil
        reload()
        let reviewed = Set(ids)
        let eligible = Set(pending.map(\.localIdentifier))
        guard authorized, !reviewed.isEmpty, reviewed == eligible else {
            error = AppLanguage.localized("Deletion list changed. Review it again."); return
        }
        deleting = true
        defer { deleting = false }
        let options = PHFetchOptions(); options.includeAllBurstAssets = true
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: Array(reviewed), options: options)
        var targets: [PHAsset] = []
        fetched.enumerateObjects { asset, _, _ in targets.append(asset) }
        let keepers = Set(reviewed.compactMap { decisionByID[$0]?.keeperID })
        var availableKeepers = Set<String>()
        if !keepers.isEmpty {
            let keeperFetch = PHAsset.fetchAssets(withLocalIdentifiers: Array(keepers), options: options)
            keeperFetch.enumerateObjects { asset, _, _ in availableKeepers.insert(asset.localIdentifier) }
        }
        guard Set(targets.map(\.localIdentifier)) == reviewed,
              ReviewSafety.validDeletion(selected: reviewed, requiredKeepers: keepers, availableKeepers: availableKeepers),
              targets.allSatisfy({ asset in
                  asset.canPerform(.delete) && (!protectFavorites || !asset.isFavorite) &&
                  decisionByID[asset.localIdentifier]?.revision == reviewRevision(asset)
              }) else {
            reload(); error = AppLanguage.localized("Deletion list changed. Review it again."); return
        }
        let totalBytes = targets.reduce(Int64(0)) { $0 + (decisionByID[$1.localIdentifier]?.knownBytes ?? MediaSizing.estimate($1)) }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(targets as NSArray)
            }
            deletionHistory.append(CleanupRecord(date: Date(), count: reviewed.count, estimatedBytes: totalBytes))
            if let data = try? JSONEncoder().encode(deletionHistory) { UserDefaults.standard.set(data, forKey: "SwipeClean.history") }
            decisions.removeAll { reviewed.contains($0.id) }
            reindex(); persist(); reload()
            deletedCount = reviewed.count
        } catch {
            self.error = error.localizedDescription
            reload()
        }
    }
    private func reindex() {
        decisionIDs = Set(decisions.map(\.id))
        keeperIDs = Set(decisions.filter(\.delete).compactMap(\.keeperID))
        markedIDs = Set(decisions.filter(\.delete).map(\.id))
        decisionByID = Dictionary(decisions.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }
    func flushProgress() {
        persistenceTask?.cancel(); persistenceTask = nil
        writeProgress(); intelligence.flushProgress(); saveQueue.sync {}
    }
    private func persist() {
        persistenceTask?.cancel()
        persistenceTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            guard let self else { return }
            self.writeProgress(); self.persistenceTask = nil
        }
    }
    private func writeProgress() {
        let snapshot = decisions
        let storageKey = key
        saveQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) {
                UserDefaults.standard.set(data, forKey: storageKey)
            }
        }
    }
}
