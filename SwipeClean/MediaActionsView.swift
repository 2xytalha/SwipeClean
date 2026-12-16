import SwiftUI
import Photos
import UIKit
import UniformTypeIdentifiers

private enum MediaActionError: LocalizedError {
    case unavailable, albumUnavailable, emptyAlbumChanged
    var errorDescription: String? {
        switch self {
        case .unavailable: AppLanguage.localized("Media resource unavailable")
        case .albumUnavailable: AppLanguage.localized("This album cannot be edited")
        case .emptyAlbumChanged: AppLanguage.localized("The album is no longer empty")
        }
    }
}

private enum MediaLibraryActions {
    static func stillCopy(_ asset: PHAsset) async throws {
        guard asset.mediaSubtypes.contains(.photoLive) else { throw MediaActionError.unavailable }
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            let options = PHImageRequestOptions()
            options.version = .current
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, info in
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                if let error = info?[PHImageErrorKey] as? Error { continuation.resume(throwing: error) }
                else if (info?[PHImageCancelledKey] as? Bool) == true { continuation.resume(throwing: CancellationError()) }
                else if let data, !data.isEmpty { continuation.resume(returning: data) }
                else { continuation.resume(throwing: MediaActionError.unavailable) }
            }
        }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: data, options: nil)
            request.creationDate = asset.creationDate
            request.location = asset.location
        }
    }

    static func rawCopy(_ asset: PHAsset) async throws -> URL {
        guard let resource = PHAssetResource.assetResources(for: asset).first(where: {
            UTType($0.uniformTypeIdentifier)?.conforms(to: .rawImage) == true
        }) else { throw MediaActionError.unavailable }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Dustlet-RAW-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fileName = (resource.originalFilename as NSString).lastPathComponent
        let ext = UTType(resource.uniformTypeIdentifier)?.preferredFilenameExtension ?? "dng"
        let url = folder.appendingPathComponent(fileName.isEmpty || fileName == "." || fileName == ".." ? "photo." + ext : fileName)
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let options = PHAssetResourceRequestOptions()
                options.isNetworkAccessAllowed = true
                PHAssetResourceManager.default().writeData(for: resource, toFile: url, options: options) { error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: ()) }
                }
            }
            guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) > 0 else { throw MediaActionError.unavailable }
            return url
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    static func editableAlbum(_ id: String) -> PHAssetCollection? {
        guard let album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject,
              album.assetCollectionType == .album,
              album.assetCollectionSubtype == .albumRegular,
              album.canPerform(.addContent) else { return nil }
        return album
    }

    static func members(_ album: PHAssetCollection) -> Set<String> {
        let options = PHFetchOptions()
        options.includeAllBurstAssets = true
        options.includeHiddenAssets = true
        let assets = PHAsset.fetchAssets(in: album, options: options)
        var ids = Set<String>()
        assets.enumerateObjects { asset, _, _ in ids.insert(asset.localIdentifier) }
        return ids
    }

    static func add(_ asset: PHAsset, to id: String) async throws {
        guard let album = editableAlbum(id),
              PHAsset.fetchAssets(withLocalIdentifiers: [asset.localIdentifier], options: nil).count == 1
        else { throw MediaActionError.albumUnavailable }
        if members(album).contains(asset.localIdentifier) { return }
        var requested = false
        try await PHPhotoLibrary.shared().performChanges {
            guard let request = PHAssetCollectionChangeRequest(for: album) else { return }
            request.addAssets([asset] as NSArray)
            requested = true
        }
        guard requested else { throw MediaActionError.albumUnavailable }
    }

    static func emptyAlbums() -> [AlbumEntry] {
        // A limited Photos grant can hide album members; never infer emptiness from it.
        guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized else { return [] }
        var result: [AlbumEntry] = []
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil).enumerateObjects { album, _, _ in
            if album.canPerform(.delete), members(album).isEmpty {
                result.append(AlbumEntry(id: album.localIdentifier, title: album.localizedTitle ?? AppLanguage.localized("Album")))
            }
        }
        return result.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func removeEmpty(_ ids: Set<String>) async throws {
        guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized else { throw MediaActionError.albumUnavailable }
        var albums: [PHAssetCollection] = []
        for id in ids {
            guard let album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject,
                  album.assetCollectionType == .album, album.assetCollectionSubtype == .albumRegular,
                  album.canPerform(.delete), members(album).isEmpty else { throw MediaActionError.emptyAlbumChanged }
            albums.append(album)
        }
        guard !albums.isEmpty else { return }
        // PhotoKit album deletion removes collections, never the underlying photos.
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.deleteAssetCollections(albums as NSArray)
        }
    }
}

struct MediaActionsView: View {
    let asset: PHAsset
    @ObservedObject var model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var copied = false
    @State private var exported: URL?
    @State private var confirmStill = false
    @State private var rendered: StudioOutput?
    @State private var renderedFolder: URL?
    @State private var renderFormat: StudioFormat = .jpeg
    @State private var renderSaved = false
    @State private var confirmRenderSave = false
    @State private var error: String?

    private var rawResource: PHAssetResource? {
        PHAssetResource.assetResources(for: asset).first { UTType($0.uniformTypeIdentifier)?.conforms(to: .rawImage) == true }
    }
    private var raw: Bool { rawResource != nil }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    AssetPreview(asset: asset, thumbnail: true)
                        .frame(height: 190).clipShape(RoundedRectangle(cornerRadius: 18))
                    if asset.mediaSubtypes.contains(.photoLive) {
                        Button { confirmStill = true } label: {
                            Label(copied ? "Still copy saved" : "Save as still photo", systemImage: copied ? "checkmark.circle" : "livephoto.slash")
                        }.disabled(busy || copied)
                        Text("A new still photo is saved. The original Live Photo is kept.").font(.footnote).foregroundStyle(.secondary)
                    }
                    if let rawResource {
                        LabeledContent("Original file", value: rawResource.originalFilename)
                        LabeledContent("Resolution", value: "\(asset.pixelWidth) × \(asset.pixelHeight)")
                        LabeledContent("RAW format", value: UTType(rawResource.uniformTypeIdentifier)?.preferredFilenameExtension?.uppercased() ?? rawResource.uniformTypeIdentifier)
                        if let exported {
                            if let bytes = try? exported.resourceValues(forKeys: [.fileSizeKey]).fileSize { LabeledContent("Original size", value: MediaSizing.format(Int64(bytes))) }
                            ShareLink(item: exported) { Label("Share original RAW file", systemImage: "square.and.arrow.up") }
                        } else {
                            Button { Task { await exportRaw() } } label: { Label("Prepare RAW export", systemImage: "square.and.arrow.up") }.disabled(busy)
                        }
                        Text("The original RAW data is exported without conversion.").font(.footnote).foregroundStyle(.secondary)
                        Picker("Rendered copy format", selection: $renderFormat) {
                            Text("JPEG").tag(StudioFormat.jpeg)
                            Text("HEIC").tag(StudioFormat.heic)
                        }.disabled(busy || rendered != nil)
                        if let rendered {
                            LabeledContent("Rendered size", value: MediaSizing.format(rendered.bytes))
                            ShareLink(item: rendered.url) { Label("Share rendered copy", systemImage: "square.and.arrow.up") }
                            Button(renderSaved ? "Copy saved" : "Save rendered copy") { confirmRenderSave = true }.disabled(busy || renderSaved)
                            Button("Discard rendered copy", role: .destructive) { clearRender() }.disabled(busy)
                        } else {
                            Button("Prepare rendered copy") { Task { await render() } }.disabled(busy)
                        }
                        Text("Rendered copies use the current photo appearance and may not preserve RAW data or all metadata. The original remains unchanged.").font(.caption).foregroundStyle(.secondary)
                    }
                    if busy { ProgressView() }
                }
            }
            .navigationTitle("Media actions")
            .toolbar { Button("Done") { dismiss() }.disabled(busy) }
            .interactiveDismissDisabled(busy)
            .confirmationDialog("Save a separate still photo?", isPresented: $confirmStill, titleVisibility: .visible) {
                Button("Save as still photo") { Task { await saveStill() } }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Save rendered copy to Photos?", isPresented: $confirmRenderSave, titleVisibility: .visible) {
                Button("Save rendered copy") { Task { await saveRender() } }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Operation failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
        }
        .onDisappear { if let exported { try? FileManager.default.removeItem(at: exported.deletingLastPathComponent()) }; clearRender() }
    }
    private func clearRender() {
        if let renderedFolder { try? FileManager.default.removeItem(at: renderedFolder) }
        rendered = nil; renderedFolder = nil; renderSaved = false
    }
    @MainActor private func render() async {
        guard raw, !busy, rendered == nil else { return }
        busy = true; defer { busy = false }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Dustlet-Rendered-" + UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            renderedFolder = folder
            var settings = StudioSettings()
            settings.format = renderFormat; settings.quality = 0.95
            rendered = try await StudioEngine.process(asset, tool: .photoConvert, settings: settings, folder: folder)
        } catch {
            clearRender(); self.error = error.localizedDescription
        }
    }
    @MainActor private func saveRender() async {
        guard let rendered, !busy, !renderSaved else { return }
        busy = true; defer { busy = false }
        do { try await StudioEngine.save(rendered); renderSaved = true; model.reload() }
        catch { self.error = error.localizedDescription }
    }
    @MainActor private func saveStill() async {
        guard !busy, !copied else { return }
        busy = true; defer { busy = false }
        do { try await MediaLibraryActions.stillCopy(asset); copied = true; model.reload() }
        catch { self.error = error.localizedDescription }
    }
    @MainActor private func exportRaw() async {
        guard !busy, exported == nil else { return }
        busy = true; defer { busy = false }
        do { exported = try await MediaLibraryActions.rawCopy(asset) }
        catch { self.error = error.localizedDescription }
    }
}

struct AlbumToolsView: View {
    @ObservedObject var model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @State private var empty: [AlbumEntry] = []
    @State private var selected = Set<String>()
    @State private var busy = false
    @State private var confirm = false
    @State private var error: String?

    private var editable: [AlbumEntry] {
        model.albums.filter { MediaLibraryActions.editableAlbum($0.id) != nil }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Swipe right to add to an album, left to skip. This never deletes photos.").font(.footnote).foregroundStyle(.secondary)
                    if editable.isEmpty {
                        Text("No editable albums").foregroundStyle(.secondary)
                    }
                    ForEach(editable) { album in
                        NavigationLink {
                            AlbumSwipeView(model: model, album: album)
                        } label: {
                            Label(album.title, systemImage: "folder")
                        }
                    }
                } header: { Text("Swipe into albums") }
                Section {
                    if model.authorization != .authorized {
                        Text("Full photo access is required to verify empty albums.").font(.footnote).foregroundStyle(.secondary)
                    } else if empty.isEmpty {
                        Text("No empty albums found").foregroundStyle(.secondary)
                    } else {
                        ForEach(empty) { album in
                            Button {
                                if selected.contains(album.id) { selected.remove(album.id) } else { selected.insert(album.id) }
                            } label: {
                                HStack {
                                    Label(album.title, systemImage: "folder")
                                    Spacer()
                                    Image(systemName: selected.contains(album.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected.contains(album.id) ? DustletBrand.indigo : Color.secondary)
                                }.foregroundStyle(.primary)
                            }.buttonStyle(.plain).disabled(busy)
                        }
                        Button("Remove selected empty albums", role: .destructive) { confirm = true }
                            .disabled(selected.isEmpty || busy)
                    }
                    if busy { ProgressView() }
                } header: { Text("Empty albums") }
                footer: { Text("Only verified empty personal albums can be removed. Photos are not deleted.") }
            }
            .navigationTitle("Album tools")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .topBarTrailing) { Button { refresh() } label: { Image(systemName: "arrow.clockwise") }.disabled(busy).accessibilityLabel("Scan again") }
            }
            .interactiveDismissDisabled(busy)
            .onAppear { refresh() }
            .confirmationDialog("Remove selected empty albums?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Remove selected empty albums", role: .destructive) { Task { await remove() } }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Operation failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
        }
    }
    private func refresh() {
        model.reload()
        empty = MediaLibraryActions.emptyAlbums()
        selected.formIntersection(Set(empty.map(\.id)))
    }
    @MainActor private func remove() async {
        guard !busy, !selected.isEmpty else { return }
        let ids = selected
        busy = true; defer { busy = false }
        do { try await MediaLibraryActions.removeEmpty(ids); selected.removeAll() }
        catch { self.error = error.localizedDescription }
        refresh()
    }
}

private struct AlbumSwipeView: View {
    @ObservedObject var model: LibraryModel
    let album: AlbumEntry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var queue: [PHAsset] = []
    @State private var index = 0
    @State private var added = 0
    @State private var ready = false
    @State private var loaded = false
    @State private var busy = false
    @State private var offset: CGFloat = 0
    @State private var error: String?

    var body: some View {
        VStack(spacing: 16) {
            if loaded {
                ProgressView(value: Double(index), total: Double(max(1, queue.count)))
                HStack {
                    Text("\(index) / \(queue.count)").font(.headline.monospacedDigit())
                    Spacer()
                    Text("Added: \(added)").foregroundStyle(.secondary)
                }
                if index < queue.count {
                    let asset = queue[index]
                    ZStack {
                        AssetPreview(asset: asset, onReady: { ready = $0 }).id(asset.localIdentifier)
                        if abs(offset) > 25 {
                            Image(systemName: offset > 0 ? "folder.badge.plus" : "arrow.right")
                                .font(.system(size: 54, weight: .semibold))
                                .foregroundStyle(.white).shadow(radius: 10)
                        }
                        if busy { ProgressView().tint(.white).padding(20).background(.ultraThinMaterial, in: Circle()) }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 26))
                    .offset(x: offset)
                    .rotationEffect(.degrees(reduceMotion ? 0 : Double(offset / 35)))
                    .gesture(DragGesture(minimumDistance: 18).onChanged { value in
                        guard !busy else { return }
                        offset = value.translation.width
                    }.onEnded { value in
                        guard !busy else { return }
                        if value.translation.width > 90 && ready { Task { await add(asset) } }
                        else if value.translation.width < -90 { advance() }
                        else { resetOffset() }
                    })
                    HStack(spacing: 12) {
                        Button { advance() } label: { Label("Skip", systemImage: "arrow.right").frame(maxWidth: .infinity) }
                            .buttonStyle(.bordered).disabled(busy)
                        Button { Task { await add(asset) } } label: { Label("Add to album", systemImage: "folder.badge.plus").frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent).disabled(busy || !ready)
                    }
                    Text("Swipe right to add to an album, left to skip. This never deletes photos.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                } else {
                    Spacer()
                    ContentUnavailableView("All caught up!", systemImage: "checkmark.seal")
                    Spacer()
                }
            } else { ProgressView() }
        }.padding(18)
            .navigationTitle(album.title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(busy)
            .interactiveDismissDisabled(busy)
            .onAppear {
                guard !loaded else { return }
                guard let collection = MediaLibraryActions.editableAlbum(album.id) else {
                    error = AppLanguage.localized("This album cannot be edited"); loaded = true; return
                }
                let members = MediaLibraryActions.members(collection)
                queue = model.assets.filter { !members.contains($0.localIdentifier) }
                loaded = true
            }
            .alert("Operation failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
    }
    private func resetOffset() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) { offset = 0 }
    }
    private func advance() {
        guard index < queue.count else { return }
        ready = false
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { index += 1; offset = 0 }
    }
    @MainActor private func add(_ asset: PHAsset) async {
        guard !busy, ready, index < queue.count, queue[index].localIdentifier == asset.localIdentifier else { resetOffset(); return }
        busy = true; defer { busy = false }
        do { try await MediaLibraryActions.add(asset, to: album.id); added += 1; advance() }
        catch { self.error = error.localizedDescription; resetOffset() }
    }
}
