import SwiftUI
import Photos

struct MediaReviewGroup: Identifiable {
    let id: String
    let assets: [PHAsset]
}
struct MediaGroupReview: View {
    @ObservedObject var model: LibraryModel
    let category: MediaFilter
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                if category.requiresScan && !model.scanFinished {
                    Section {
                        Text("Scan required")
                        if let progress = model.scanProgress {
                            ProgressView(value: progress)
                            Button("Cancel scan", role: .cancel) { model.cancelScan() }.disabled(model.scanCancelled)
                        } else { Button("Scan again") { model.startScan() } }
                    }
                } else {
                    let groups = model.groupCandidates(category)
                    Section {
                        Text("Choose a group to compare its media. Favorites are protected and at least one item must remain when marking a group.")
                            .font(.footnote).foregroundStyle(.secondary)
                        LabeledContent("Groups", value: groups.count.formatted())
                    }
                    if groups.isEmpty { ContentUnavailableView("No groups found", systemImage: "square.stack") }
                    ForEach(groups) { group in
                        NavigationLink {
                            MediaGroupDetail(model: model, category: category, group: group)
                        } label: {
                            HStack(spacing: 12) {
                                if let first = group.assets.first {
                                    AssetPreview(asset: first, thumbnail: true).frame(width: 76, height: 76).clipShape(RoundedRectangle(cornerRadius: 13))
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(group.assets.count) items").font(.headline)
                                    if let date = group.assets.first?.creationDate { Text(date, style: .date).font(.caption).foregroundStyle(.secondary) }
                                    if category == .verifiedPhotos || category == .verifiedVideos {
                                        Text("Verified identical files").font(.caption).foregroundStyle(DustletBrand.indigo)
                                    }
                                }
                            }
                        }
                    }
                }
            }.navigationTitle(Text(category.title)).toolbar { Button("Done") { dismiss() } }
        }
    }
}
private struct MediaGroupDetail: View {
    @ObservedObject var model: LibraryModel
    let category: MediaFilter
    let group: MediaReviewGroup
    @State private var selected = Set<String>()
    @State private var preview: PHAsset?
    @State private var showPreview = false
    @State private var confirm = false
    @State private var error = false
    @State private var showDeletionReview = false
    private var reviewed: Set<String> { Set(model.decisions.map(\.id)) }
    private var pending: Set<String> { Set(model.pending.map(\.localIdentifier)) }
    private var live: MediaReviewGroup? { model.groupCandidates(category).first { $0.id == group.id } }
    private var items: [PHAsset] { live?.assets ?? [] }
    private var eligible: [PHAsset] { items.filter { !model.favorite($0) && !reviewed.contains($0.localIdentifier) && model.canMark($0) } }
    private var valid: Bool {
        !selected.isEmpty && selected.isSubset(of: Set(eligible.map(\.localIdentifier))) && items.contains { !selected.contains($0.localIdentifier) && !pending.contains($0.localIdentifier) }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if items.isEmpty { ContentUnavailableView("Scan required", systemImage: "arrow.clockwise", description: Text("Start a new scan to refresh results.")) }
                else {
                    Text("Suggested keeper is shown first. Review every selection before marking it.").font(.footnote).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(items, id: \.localIdentifier) { asset in
                            let id = asset.localIdentifier
                            let locked = model.favorite(asset) || reviewed.contains(id) || !model.canMark(asset)
                            VStack(alignment: .leading, spacing: 6) {
                                Button { preview = asset; showPreview = true } label: {
                                    AssetPreview(asset: asset, thumbnail: true).frame(height: 140).clipShape(RoundedRectangle(cornerRadius: 16))
                                        .overlay(alignment: .topTrailing) { Image(systemName: "arrow.up.left.and.arrow.down.right").padding(8).background(.ultraThinMaterial, in: Circle()).padding(6) }
                                }.buttonStyle(.plain)
                                HStack {
                                    if model.favorite(asset) { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                                    if id == items.first?.localIdentifier { Image(systemName: "star.fill").foregroundStyle(.orange).accessibilityLabel("Suggested keeper") }
                                    Spacer()
                                    Text(model.scanResults.verifiedBytes[id].map { MediaSizing.format($0) } ?? "≈ " + MediaSizing.format(MediaSizing.estimate(asset))).font(.caption)
                                }
                                Button {
                                    if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
                                } label: {
                                    Label(pending.contains(id) ? "Marked" : reviewed.contains(id) ? "Reviewed" : model.favorite(asset) ? "Favorite" : "Mark for review", systemImage: selected.contains(id) || pending.contains(id) ? "checkmark.circle.fill" : "circle")
                                        .font(.caption.weight(.medium)).frame(maxWidth: .infinity)
                                }.buttonStyle(.bordered).disabled(locked)
                            }.padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                        }
                    }
                    if category == .verifiedPhotos || category == .verifiedVideos {
                        Button("Select verified copies except keeper") {
                            let available = items.filter { !pending.contains($0.localIdentifier) }
                            guard let keeper = available.first else { return }
                            selected = Set(eligible.filter { $0.localIdentifier != keeper.localIdentifier }.map(\.localIdentifier))
                        }.buttonStyle(.bordered).disabled(eligible.isEmpty)
                    }
                    Button("Mark selected for review") { confirm = true }.buttonStyle(.borderedProminent).disabled(!valid)
                    Button("Review deletion list") { showDeletionReview = true }.buttonStyle(.bordered).disabled(model.pending.isEmpty)
                    Text("Marking is not deletion. Final removal requires the deletion review and iOS confirmation.").font(.caption).foregroundStyle(.secondary)
                }
            }.padding(16)
        }.navigationTitle("\(items.count) items").navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(isPresented: $showPreview) { if let preview { ZoomPreview(asset: preview) } }
            .sheet(isPresented: $showDeletionReview) { ReviewView(model: model) }
            .confirmationDialog("Mark selected for review?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Mark selected for review") {
                    if model.groupMark(selected, groupID: group.id, category: category) { selected = [] } else { error = true }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("An item changed. Refresh and review again.", isPresented: $error) { Button("OK") { selected = [] } }
    }
}
