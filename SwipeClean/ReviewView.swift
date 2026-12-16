import SwiftUI
import Photos

struct ReviewView: View {
    @ObservedObject var model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false
    @State private var confirmedIDs: [String] = []
    @State private var preview: PHAsset?
    @State private var showPreview = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("Nothing is deleted until you confirm with iOS. Tap an item to preview or restore it.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal)
                if model.scanProgress != nil {
                    Label("Finish or cancel the scan before deleting marked media.", systemImage: "shield.lefthalf.filled").font(.caption).foregroundStyle(.secondary).padding(.horizontal)
                }
                if model.refreshedReviewCount > 0 {
                    Label("Changed media returned to review", systemImage: "arrow.clockwise").font(.caption).foregroundStyle(.secondary)
                }
                if !model.pending.isEmpty {
                    LabeledContent { Text(MediaSizing.format(model.estimatedPendingBytes)) } label: { Text(model.hasEstimatedPendingBytes ? "Estimated pending size" : "Verified pending size") }.font(.caption).padding(.horizontal)
                }
                if model.pending.isEmpty {
                    ContentUnavailableView("No items to delete", systemImage: "trash.slash")
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                            ForEach(model.pending, id: \.localIdentifier) { asset in
                                Button {
                                    preview = asset
                                    showPreview = true
                                } label: {
                                    AssetPreview(asset: asset, thumbnail: true)
                                        .frame(height: 112).clipShape(RoundedRectangle(cornerRadius: 12))
                                        .overlay(alignment: .topTrailing) {
                                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.white)
                                                .padding(6).background(.red, in: Circle()).padding(5)
                                        }
                                }.buttonStyle(.plain).disabled(confirm || model.deleting)
                            }
                        }.padding(.horizontal)
                    }
                }
                Spacer(minLength: 0)
                VStack(spacing: 12) {
                    if confirm {
                        Text("Delete \(confirmedIDs.count) items?").font(.headline)
                        Text("Deleted media goes to the Recently Deleted album.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button(role: .destructive) {
                            let ids = confirmedIDs
                            confirm = false
                            Task { await model.deleteReviewed(ids); if model.deletedCount != nil { dismiss() } }
                        } label: {
                            Text("Continue to iOS confirmation").frame(maxWidth: .infinity).padding(8)
                        }
                        .buttonStyle(.borderedProminent).tint(.red).disabled(model.deleting || model.scanProgress != nil || Set(confirmedIDs) != Set(model.pending.map(\.localIdentifier)))
                        Button("Cancel") { confirm = false }.buttonStyle(.bordered)
                    } else {
                        Button(role: .destructive) {
                            confirmedIDs = model.pending.map(\.localIdentifier)
                            confirm = true
                        } label: {
                            if model.deleting { ProgressView().frame(maxWidth: .infinity).padding(8) }
                            else { Text("Delete \(model.pending.count) items").frame(maxWidth: .infinity).padding(8) }
                        }.buttonStyle(.borderedProminent).tint(.red)
                        .disabled(model.pending.isEmpty || model.deleting || model.scanProgress != nil)
                    }
                }.padding()
            }
            .navigationTitle("Review deletion list")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() }.disabled(model.deleting) }
            }
            .interactiveDismissDisabled(model.deleting)
            .onChange(of: model.pending.map(\.localIdentifier)) { _, ids in
                if confirm && Set(ids) != Set(confirmedIDs) { confirm = false; confirmedIDs = [] }
            }
            .sheet(isPresented: $showPreview) {
                if let preview {
                    VStack {
                        AssetPreview(asset: preview).id(preview.localIdentifier).clipShape(RoundedRectangle(cornerRadius: 22))
                        Button("Restore to review") { model.restore(preview); showPreview = false }
                            .buttonStyle(.borderedProminent).padding()
                        Button("Done") { showPreview = false }.padding(.bottom)
                    }.padding()
                }
            }
            .alert("Unable to delete", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
                Button("OK") { model.error = nil }
            } message: { Text(model.error ?? "") }
        }
    }
}
