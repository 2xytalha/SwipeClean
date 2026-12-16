import SwiftUI
import Photos
import Vision
import UIKit

enum CleanupKind: String, Codable, CaseIterable, Identifiable {
    case screenshots, recordings, large, videos, old, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .screenshots: "Screenshots"
        case .recordings: "Screen recordings"
        case .large: "Large files"
        case .videos: "Videos"
        case .old: "Older media"
        case .other: "Other media"
        }
    }
    var symbol: String {
        switch self {
        case .screenshots: "iphone"
        case .recordings: "record.circle"
        case .large: "externaldrive"
        case .videos: "video"
        case .old: "calendar"
        case .other: "photo"
        }
    }
    static func classify(_ asset: PHAsset) -> CleanupKind {
        if asset.mediaSubtypes.contains(.photoScreenshot) { return .screenshots }
        if asset.mediaSubtypes.contains(.videoScreenRecording) { return .recordings }
        if MediaSizing.estimate(asset) >= 50_000_000 { return .large }
        if asset.mediaType == .video { return .videos }
        if let date = asset.creationDate, Date().timeIntervalSince(date) > 365 * 86400 { return .old }
        return .other
    }
    func matches(_ asset: PHAsset) -> Bool {
        switch self {
        case .screenshots: asset.mediaSubtypes.contains(.photoScreenshot)
        case .recordings: asset.mediaSubtypes.contains(.videoScreenRecording)
        case .large: MediaSizing.estimate(asset) >= 50_000_000
        case .videos: asset.mediaType == .video
        case .old: asset.creationDate.map { Date().timeIntervalSince($0) > 365 * 86400 } ?? false
        case .other: Self.classify(asset) == .other
        }
    }
}
struct CleanupRule: Codable, Equatable {
    var kind: CleanupKind = .screenshots
    var minAgeDays: Int = 30
    var minimumMB: Int = 0
    func matches(_ asset: PHAsset) -> Bool {
        guard kind.matches(asset), !asset.isFavorite else { return false }
        if minAgeDays > 0 {
            guard let date = asset.creationDate, Date().timeIntervalSince(date) >= Double(minAgeDays) * 86400 else { return false }
        }
        return MediaSizing.estimate(asset) >= Int64(minimumMB) * 1_000_000
    }
}
struct NamedCleanupRule: Codable, Identifiable {
    var id = UUID()
    var name: String
    var rule: CleanupRule
}
private struct LearningEvent: Codable {
    var id: String
    let kind: CleanupKind
    let delete: Bool
}
struct CleanupSuggestion: Identifiable {
    let kind: CleanupKind
    let assets: [PHAsset]
    let marked: Int
    let reviewed: Int
    var id: String { kind.rawValue }
    var rate: Double { Double(marked) / Double(max(1, reviewed)) }
    var bytes: Int64 { assets.reduce(0) { $0 + MediaSizing.estimate($1) } }
}
@MainActor
final class PersonalIntelligence: ObservableObject {
    @Published var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: "Dustlet.learning.enabled") }
    }
    @Published private var events: [LearningEvent] = []
    private let learningSaveQueue = DispatchQueue(label: "Dustlet.learning.save", qos: .utility)
    private var learningSaveTask: Task<Void, Never>?
    @Published var savedRules: [NamedCleanupRule] = [] {
        didSet { if let data = try? JSONEncoder().encode(savedRules) { UserDefaults.standard.set(data, forKey: "Dustlet.cleanup.rules") } }
    }
    @Published var rule: CleanupRule {
        didSet {
            if let data = try? JSONEncoder().encode(rule) { UserDefaults.standard.set(data, forKey: "Dustlet.cleanup.rule") }
        }
    }
    init() {
        enabled = UserDefaults.standard.object(forKey: "Dustlet.learning.enabled") as? Bool ?? false
        if let data = UserDefaults.standard.data(forKey: "Dustlet.learning.events"), let stored = try? JSONDecoder().decode([LearningEvent].self, from: data) { events = stored }
        if let data = UserDefaults.standard.data(forKey: "Dustlet.cleanup.rule"), let stored = try? JSONDecoder().decode(CleanupRule.self, from: data) { rule = stored }
        else { rule = CleanupRule() }
        if let data = UserDefaults.standard.data(forKey: "Dustlet.cleanup.rules"), let stored = try? JSONDecoder().decode([NamedCleanupRule].self, from: data) { savedRules = stored }
    }
    func saveRule(name: String, replacing id: UUID?) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if let id, let index = savedRules.firstIndex(where: { $0.id == id }) { savedRules[index].name = clean; savedRules[index].rule = rule }
        else if savedRules.count < 50 { savedRules.append(NamedCleanupRule(name: clean, rule: rule)) }
    }
    var count: Int { events.count }
    func record(_ asset: PHAsset, delete: Bool) {
        guard enabled else { return }
        events.removeAll { $0.id == asset.localIdentifier }
        events.append(LearningEvent(id: asset.localIdentifier, kind: CleanupKind.classify(asset), delete: delete))
        if events.count > 5000 { events.removeFirst(events.count - 5000) }
        persist()
    }
    func remove(_ id: String) {
        guard events.contains(where: { $0.id == id }) else { return }
        events.removeAll { $0.id == id }
        persist()
    }
    func reset() {
        events = []; persist()
    }
    private func persist() {
        learningSaveTask?.cancel()
        learningSaveTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            self?.writeEvents()
        }
    }
    private func writeEvents() {
        let snapshot = events
        learningSaveQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) { UserDefaults.standard.set(data, forKey: "Dustlet.learning.events") }
        }
    }
    func flushProgress() {
        learningSaveTask?.cancel(); learningSaveTask = nil
        writeEvents(); learningSaveQueue.sync {}
    }
    func suggestions(_ assets: [PHAsset]) -> [CleanupSuggestion] {
        guard enabled else { return [] }
        let grouped = Dictionary(grouping: events, by: \.kind)
        return grouped.compactMap { kind, values in
            let marked = values.filter(\.delete).count
            guard values.count >= 3, Double(marked)/Double(values.count) >= 0.6 else { return nil }
            let matches = assets.filter { CleanupKind.classify($0) == kind }
            guard !matches.isEmpty else { return nil }
            return CleanupSuggestion(kind: kind, assets: matches, marked: marked, reviewed: values.count)
        }.sorted { a,b in a.rate == b.rate ? a.bytes > b.bytes : a.rate > b.rate }
    }
    func plan(_ assets: [PHAsset], target: Int64) -> [PHAsset] {
        let ranked = assets.sorted { a,b in
            let x = MediaSizing.estimate(a), y = MediaSizing.estimate(b)
            return x == y ? a.localIdentifier < b.localIdentifier : x > y
        }
        var total: Int64 = 0
        var result: [PHAsset] = []
        for asset in ranked where total < target && result.count < 1000 {
            result.append(asset); total += MediaSizing.estimate(asset)
        }
        return result
    }
}

enum ReferenceSearch {
    struct Match {
        let id: String
        let distance: Float
    }
    // Use local thumbnails only. Search the most recent 1,500 accessible photos.
    static func search(reference: PHAsset, candidates: [PHAsset], progress: @escaping (Double) async -> Void) async -> [Match] {
        guard let referencePrint = feature(reference) else { return [] }
        var matches: [Match] = []
        let photos = Array(candidates.lazy.filter { $0.mediaType == .image && $0.localIdentifier != reference.localIdentifier }.prefix(1500))
        for (index, asset) in photos.enumerated() {
            if Task.isCancelled { break }
            if let print = feature(asset) {
                var distance: Float = 0
                if (try? referencePrint.computeDistance(&distance, to: print)) != nil, distance <= 0.35 {
                    matches.append(Match(id: asset.localIdentifier, distance: distance))
                }
            }
            if index % 20 == 0 { await progress(Double(index + 1) / Double(max(1, photos.count))) }
        }
        await progress(1)
        return Array(matches.sorted { $0.distance < $1.distance }.prefix(100))
    }
    private static func feature(_ asset: PHAsset) -> VNFeaturePrintObservation? {
        autoreleasepool {
            let options = PHImageRequestOptions()
            options.isSynchronous = true
            options.isNetworkAccessAllowed = false
            options.deliveryMode = .fastFormat
            options.resizeMode = .fast
            var image: UIImage?
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 384, height: 384), contentMode: .aspectFit, options: options) { value, _ in image = value }
            guard let cg = image?.cgImage else { return nil }
            let request = VNGenerateImageFeaturePrintRequest()
            do { try VNImageRequestHandler(cgImage: cg, options: [:]).perform([request]); return request.results?.first }
            catch { return nil }
        }
    }
}

struct PersonalIntelligenceView: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject var intelligence: PersonalIntelligence
    let onReview: ([PHAsset]) -> Void
    @State private var targetGB: Double = 1
    @State private var targetResults: [PHAsset] = []
    @State private var ruleResults: [PHAsset] = []
    @State private var planned = false
    @State private var matchedRule = false
    @State private var reset = false
    @State private var showSearch = false
    @State private var ruleName = ""
    @State private var editingRule: UUID?
    @Environment(\.dismiss) private var dismiss
    private var available: [PHAsset] {
        let reviewed = Set(model.decisions.map(\.id))
        return model.assets.filter { !model.favorite($0) && !reviewed.contains($0.localIdentifier) }
    }
    private var suggestions: [CleanupSuggestion] { intelligence.suggestions(available) }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    DustletModuleHeader(symbol: "brain", title: "Personal intelligence", subtitle: "Create local cleanup suggestions, goals and rules.")
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                Section {
                    Toggle("Learn from my decisions", isOn: $intelligence.enabled)
                    Text("Learning stays on this device and never deletes anything automatically.").font(.footnote).foregroundStyle(.secondary)
                    LabeledContent("Learned decisions", value: intelligence.count.formatted())
                    Button("Reset learning", role: .destructive) { reset = true }.disabled(intelligence.count == 0)
                } header: { Text("Local learning") }
                Section {
                    if suggestions.isEmpty {
                        Text(intelligence.enabled ? "Review more media to receive personalized suggestions." : "Enable local learning to get personalized suggestions.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(suggestions) { item in
                        Button { review(item.assets) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(LocalizedStringKey(item.kind.title), systemImage: item.kind.symbol).font(.headline)
                                Text("\(item.assets.count) items").font(.caption)
                                Text(MediaSizing.format(item.bytes)).font(.subheadline.weight(.semibold))
                                Text("Marked \(item.marked) of \(item.reviewed) reviewed").font(.caption).foregroundStyle(.secondary)
                            }.foregroundStyle(.primary)
                        }
                    }
                } header: { Text("For you") } footer: { Text("Suggestions exclude favorites and already reviewed items.") }
                Section {
                    LabeledContent("Storage target", value: MediaSizing.format(Int64(targetGB * 1_000_000_000)))
                    Slider(value: $targetGB, in: 0.25...20, step: 0.25).onChange(of: targetGB) { _, _ in planned = false; targetResults = [] }
                    Button("Create cleanup plan") { targetResults = intelligence.plan(available, target: Int64(targetGB * 1_000_000_000)); planned = true }
                    if planned { resultRow(targetResults) }
                    Text("Plans prioritize larger unreviewed items. Sizes are estimated, not guaranteed storage savings.").font(.footnote).foregroundStyle(.secondary)
                } header: { Text("Storage goal") }
                Section {
                    ForEach(intelligence.savedRules) { saved in
                        HStack {
                            Button {
                                editingRule = saved.id; ruleName = saved.name; intelligence.rule = saved.rule
                            } label: { Label(saved.name, systemImage: editingRule == saved.id ? "checkmark.circle.fill" : "slider.horizontal.3") }
                                .buttonStyle(.plain)
                            Spacer()
                            Button(role: .destructive) {
                                intelligence.savedRules.removeAll { $0.id == saved.id }
                                if editingRule == saved.id { editingRule = nil; ruleName = "" }
                            } label: { Image(systemName: "trash") }.buttonStyle(.borderless).accessibilityLabel("Delete saved rule")
                        }
                    }
                    Button("New rule") { editingRule = nil; ruleName = ""; intelligence.rule = CleanupRule() }
                    TextField("Rule name", text: $ruleName)
                    Picker("Media category", selection: $intelligence.rule.kind) {
                        ForEach(CleanupKind.allCases) { item in Text(LocalizedStringKey(item.title)).tag(item) }
                    }
                    Stepper("Older than \(intelligence.rule.minAgeDays) days", value: $intelligence.rule.minAgeDays, in: 0...3650, step: 15)
                    Stepper("At least \(intelligence.rule.minimumMB) MB", value: $intelligence.rule.minimumMB, in: 0...500, step: 5)
                    Button("Save rule") { intelligence.saveRule(name: ruleName, replacing: editingRule); editingRule = nil; ruleName = "" }
                        .disabled(ruleName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (editingRule == nil && intelligence.savedRules.count >= 50))
                    Button("Find matching media") { ruleResults = available.filter { intelligence.rule.matches($0) }; matchedRule = true }
                    if matchedRule { resultRow(ruleResults) }
                } header: { Text("My smart rules") } footer: { Text("Your rule only creates a review queue. Nothing is deleted automatically.") }
                Section {
                    Button { showSearch = true } label: { Label("Find similar from a photo", systemImage: "magnifyingglass") }
                }
            }.navigationTitle("Personal intelligence").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
                .onChange(of: intelligence.rule) { _, _ in matchedRule = false; ruleResults = [] }
                .confirmationDialog("Reset learning?", isPresented: $reset, titleVisibility: .visible) {
                    Button("Reset learning", role: .destructive) { intelligence.reset() }
                    Button("Cancel", role: .cancel) {}
                }
                .sheet(isPresented: $showSearch) {
                    ReferenceSearchView(model: model) { assets in
                        showSearch = false
                        review(assets)
                    }
                }
        }
    }
    private func resultRow(_ results: [PHAsset]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(results.count) items").font(.headline)
            Text(MediaSizing.format(results.reduce(0) { $0 + MediaSizing.estimate($1) })).foregroundStyle(.secondary)
            Button("Review suggestions") { review(results) }.buttonStyle(.borderedProminent).disabled(results.isEmpty)
        }
    }
    private func review(_ assets: [PHAsset]) {
        let allowed = Set(available.map(\.localIdentifier))
        let safe = assets.filter { allowed.contains($0.localIdentifier) }
        guard !safe.isEmpty else { return }
        onReview(safe)
        dismiss()
    }
}

private struct ReferenceSearchView: View {
    @ObservedObject var model: LibraryModel
    let onReview: ([PHAsset]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection = Set<String>()
    @State private var showPicker = false
    @State private var progress: Double = 0
    @State private var busy = false
    @State private var searched = false
    @State private var matches: [PHAsset] = []
    @State private var preview: PHAsset?
    @State private var showPreview = false
    @State private var task: Task<Void, Never>?
    private var reference: PHAsset? { model.assets.first { selection.contains($0.localIdentifier) } }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let reference {
                        AssetPreview(asset: reference, thumbnail: true).frame(height: 160).clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    Button("Select reference photo") { showPicker = true }.disabled(busy)
                    Text("Searches up to 1,500 recent local photos. Cloud-only images may be skipped.").font(.caption).foregroundStyle(.secondary)
                    if busy {
                        ProgressView(value: progress)
                        Button("Cancel", role: .cancel) { task?.cancel() }
                    } else {
                        Button("Search similar photos") { task = Task { await search() } }.disabled(reference == nil)
                    }
                }
                if searched {
                    Section {
                        if matches.isEmpty { Text("No similar photos found").foregroundStyle(.secondary) }
                        ForEach(matches, id: \.localIdentifier) { asset in
                            Button {
                                preview = asset; showPreview = true
                            } label: {
                                HStack {
                                    AssetPreview(asset: asset, thumbnail: true).frame(width: 70, height: 70).clipShape(RoundedRectangle(cornerRadius: 10))
                                    if let date = asset.creationDate { Text(date, style: .date) }
                                    Spacer()
                                    Image(systemName: "chevron.forward").foregroundStyle(.secondary)
                                }
                            }.buttonStyle(.plain)
                        }
                        Button("Review suggestions") { onReview(matches) }.disabled(matches.isEmpty || busy)
                    } header: { Text("Similar photos") }
                }
            }.navigationTitle("Find similar from a photo").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() }.disabled(busy) }
                .interactiveDismissDisabled(busy)
                .sheet(isPresented: $showPicker) {
                    StudioAssetPicker(assets: model.assets.filter { $0.mediaType == .image }, selected: $selection, limit: 1)
                }
                .fullScreenCover(isPresented: $showPreview) { if let preview { ZoomPreview(asset: preview) } }
                .onChange(of: selection) { _, _ in searched = false; matches = [] }
        }
    }
    @MainActor private func search() async {
        guard let reference, !busy else { return }
        busy = true; searched = false; progress = 0; matches = []
        defer { busy = false; task = nil }
        let snapshot = model.assets
        let worker = Task.detached(priority: .utility) {
            await ReferenceSearch.search(reference: reference, candidates: snapshot) { value in
                await MainActor.run { progress = value }
            }
        }
        let results = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
        guard !Task.isCancelled else { return }
        let assets = Dictionary(uniqueKeysWithValues: model.assets.map { ($0.localIdentifier, $0) })
        matches = results.compactMap { assets[$0.id] }
        searched = true
    }
}
