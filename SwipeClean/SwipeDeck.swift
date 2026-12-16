import SwiftUI
import Photos
import UIKit
import UniformTypeIdentifiers

struct SwipeDeck: View {
    let asset: PHAsset
    @ObservedObject var model: LibraryModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicType
    @AppStorage("SwipeClean.reverse") private var reverse = false
    @AppStorage("SwipeClean.sensitivity") private var sensitivity = 90.0
    @AppStorage("SwipeClean.autoplay") private var autoplay = false
    @State private var readyRevision: String?
    @State private var committing = false
    @State private var burst = false
    @State private var preview = false
    @State private var compress = false
    @State private var mediaActions = false
    @AppStorage("Dustlet.autoLoadCloudPreviews") private var autoLoadCloudPreviews = true
    @StateObject private var motion = SwipeMotionDriver()

    private typealias Action = SwipeMotionAction
    private var previewReady: Bool {
        readyRevision == CardImageCache.revisionKey(asset) || CardImageCache.shared.cachedPreview(asset, allowNetwork: autoLoadCloudPreviews) != nil
    }
    private var canDelete: Bool { previewReady && model.canMark(asset) }
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 26).fill(Color.accentColor.opacity(0.10)).padding(6).offset(y: 6)
                if let next = model.upcoming.dropFirst().first {
                    NextSwipeCard(asset: next)
                        .id(CardImageCache.revisionKey(next))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                NativeSwipeSurface(
                    driver: motion,
                    reverse: reverse,
                    threshold: sensitivity,
                    reduceMotion: reduceMotion,
                    renderKey: renderKey,
                    assetID: asset.localIdentifier,
                    allowed: canPerform,
                    commit: commit,
                    doubleTap: { if !committing { preview = true } }
                ) {
                    frontCard
                        .id(asset.localIdentifier)
                        .environment(\.locale, locale)
                        .environment(\.layoutDirection, layoutDirection)
                        .environment(\.colorScheme, colorScheme)
                        .environment(\.dynamicTypeSize, dynamicType)
                        .tint(DustletBrand.indigo)
                }
            }.frame(maxHeight: .infinity).clipped()
            HStack(spacing: 7) {
                control("xmark", "Delete", .red, prominent: true) { perform(.delete) }.disabled(!canDelete)
                control("arrow.uturn.backward", "Undo", .secondary) { model.undo() }.disabled(model.decisions.isEmpty)
                if model.filter == .large {
                    control("arrow.down.right.and.arrow.up.left", "Compress", .secondary) { compress = true }.disabled(!previewReady || asset.mediaSubtypes.contains(.photoLive))
                }
                control("arrow.up.left.and.arrow.down.right", "Full screen", .secondary) { preview = true }
                control("checkmark", "Keep", Color.accentColor, prominent: true) { perform(.keep) }
            }.frame(maxWidth: .infinity).environment(\.layoutDirection, .leftToRight).disabled(committing)

        }
        .onDisappear { motion.cancel() }
        .onChange(of: asset.localIdentifier) { _, _ in burst = false }
        .accessibilityAction(named: Text("Keep")) { perform(.keep) }
        .accessibilityAction(named: Text("Mark for deletion")) { if canDelete { perform(.delete) } }
        .accessibilityAction(named: Text("Add to favorites")) { perform(.favorite) }
        .accessibilityAction(named: Text("Remove from favorites")) { perform(.unfavorite) }
        .sheet(isPresented: $mediaActions) { MediaActionsView(asset: asset, model: model) }
        .fullScreenCover(isPresented: $preview) { ZoomPreview(asset: asset) }
        .sheet(isPresented: $compress) {
            CompressionView(asset: asset, canRemoveOriginal: model.canMark(asset)) { removeOriginal in
                if removeOriginal { model.decide(asset, delete: true) }
                model.reload()
            }
        }
    }
    private var renderKey: String {
        [CardImageCache.revisionKey(asset), String(previewReady), String(model.canMark(asset)), String(model.favorite(asset)), String(model.scanResults.bestShots.contains(asset.localIdentifier)), String(autoplay), String(burst), String(committing), locale.identifier, String(describing: colorScheme), String(describing: layoutDirection), String(describing: dynamicType), String(reduceMotion)].joined(separator: ";")
    }
    private var frontCard: some View {
                ZStack(alignment: .bottomLeading) {
                    AssetPreview(asset: asset, cardMode: true, autoplay: autoplay, onReady: { value in
                        let revision = CardImageCache.revisionKey(asset)
                        if value && model.remaining.first?.localIdentifier == asset.localIdentifier { readyRevision = revision }
                        else if readyRevision == revision { readyRevision = nil }
                    })
                    LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom).allowsHitTesting(false)
                    SwipeCardMetadata(
                        asset: asset,
                        favorite: model.favorite(asset),
                        bestShot: model.scanResults.bestShots.contains(asset.localIdentifier),
                        protected: previewReady && !model.canMark(asset),
                        committing: committing,
                        mediaActions: { mediaActions = true }
                    ).id(CardImageCache.revisionKey(asset))
                    if burst && !reduceMotion {
                        ForEach(0..<8) { i in
                            Image(systemName: "heart.fill").font(.title2).foregroundStyle(.pink)
                                .offset(x: cos(Double(i)*Double.pi/4)*82, y: sin(Double(i)*Double.pi/4)*82).opacity(0.75)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }.allowsHitTesting(false)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 26))
                .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.12)).allowsHitTesting(false) }

    }
    private func canPerform(_ action: Action) -> Bool {
        guard !committing, model.remaining.first?.localIdentifier == asset.localIdentifier else { return false }
        switch action {
        case .keep: return model.authorized && !model.deleting
        case .delete: return previewReady && model.canMark(asset)
        case .favorite: return !model.favoriteBusy && !model.favorite(asset)
        case .unfavorite: return !model.favoriteBusy && model.favorite(asset)
        }
    }
    private func perform(_ action: Action) { motion.perform(action) }
    private func commit(_ action: Action) -> Bool {
        guard canPerform(action) else { return false }
        if action == .keep || action == .delete {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { model.decide(asset, delete: action == .delete) }
            return model.remaining.first?.localIdentifier != asset.localIdentifier
        }
        committing = true
        Task {
            await model.changeFavorite(asset, to: action == .favorite)
            if action == .favorite && model.favorite(asset) && !reduceMotion {
                burst = true
                try? await Task.sleep(for: .milliseconds(250))
                burst = false
            }
            committing = false
        }
        return true
    }
    private func control(_ icon: String, _ label: LocalizedStringKey, _ color: Color, prominent: Bool = false, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: prominent ? 23 : 18, weight: .semibold))
                    .frame(width: prominent ? 52 : 44, height: prominent ? 52 : 44)
                    .foregroundStyle(color).cleanGlass()
                Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.65)
            }.frame(minWidth: 44, maxWidth: .infinity)
        }.buttonStyle(.plain).accessibilityLabel(Text(label))
    }
}
// Metadata updates stay inside this hosted subview. They must never replace
// the gesture controller's root view or participate in swipe eligibility.
private struct SwipeCardMetadata: View {
    let asset: PHAsset
    let favorite: Bool
    let bestShot: Bool
    let protected: Bool
    let committing: Bool
    let mediaActions: () -> Void
    @State private var sourceNames: [String] = []
    @State private var hasRaw = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: asset.mediaType == .video ? "video.fill" : "photo.fill")
                    if favorite { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                    Spacer()
                    if asset.mediaType == .video { Text(Duration.seconds(asset.duration).formatted(.time(pattern: .minuteSecond))) }
                    if bestShot { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                }
                if let date = asset.creationDate { Text(date, format: .dateTime.day().month().year()).font(.headline) }
                Text("≈ \(MediaSizing.format(MediaSizing.estimate(asset)))").font(.caption)
                sourceLabel.font(.caption2).lineLimit(1)
            }.padding(16).foregroundStyle(.white).allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 8) {
                if protected {
                    Image(systemName: "lock.shield").font(.caption.weight(.semibold)).padding(10)
                        .background(.black.opacity(0.65), in: Circle()).foregroundStyle(.white)
                        .accessibilityLabel("Protected from marking")
                        .allowsHitTesting(false)
                }
                if asset.mediaSubtypes.contains(.photoLive) || hasRaw {
                    Button(action: mediaActions) {
                        Image(systemName: "ellipsis.circle.fill").font(.title2).foregroundStyle(.white)
                            .padding(8).background(.black.opacity(0.55), in: Circle())
                    }.buttonStyle(.plain).accessibilityLabel("Media actions").disabled(committing)
                }
            }.padding(12)
        }
        .task(id: CardImageCache.revisionKey(asset)) {
            // Avoid creating PhotoKit metadata jobs for cards passed immediately.
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            let current = asset
            let worker = Task.detached(priority: .utility) {
                guard !Task.isCancelled else { return ([String](), false) }
                let albums = PHAssetCollection.fetchAssetCollectionsContaining(current, with: .album, options: nil)
                var names: [String] = []
                albums.enumerateObjects { album, _, stop in
                    if Task.isCancelled { stop.pointee = true; return }
                    if let name = album.localizedTitle { names.append(name) }
                }
                guard !Task.isCancelled else { return ([String](), false) }
                let raw = PHAssetResource.assetResources(for: current).contains { UTType($0.uniformTypeIdentifier)?.conforms(to: .rawImage) == true }
                return (Array(Set(names)).sorted(), raw)
            }
            let metadata = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
            guard !Task.isCancelled else { return }
            sourceNames = metadata.0; hasRaw = metadata.1
        }
    }
    @ViewBuilder private var sourceLabel: some View {
        if !sourceNames.isEmpty {
            Label(sourceNames.joined(separator: " · "), systemImage: "folder")
        } else if asset.mediaSubtypes.contains(.photoScreenshot) {
            Label("Screenshots", systemImage: "iphone")
        } else if asset.mediaSubtypes.contains(.videoScreenRecording) {
            Label("Screen recordings", systemImage: "record.circle")
        } else if asset.sourceType.contains(.typeiTunesSynced) {
            Label("Synced media", systemImage: "arrow.triangle.2.circlepath")
        } else if asset.sourceType.contains(.typeCloudShared) {
            Label("Shared library", systemImage: "person.2")
        } else {
            Label("Photo library", systemImage: "photo.on.rectangle")
        }
    }
}

private struct NextSwipeCard: View {
    let asset: PHAsset
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AssetPreview(asset: asset, cardMode: true, passive: true)
            LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: asset.mediaType == .video ? "video.fill" : "photo.fill")
                if let date = asset.creationDate { Text(date, format: .dateTime.day().month().year()).font(.headline) }
                Text("≈ \(MediaSizing.format(MediaSizing.estimate(asset)))").font(.caption)
            }.padding(16).foregroundStyle(.white)
        }.clipShape(RoundedRectangle(cornerRadius: 26))
            .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.12)) }
    }
}
struct ZoomPreview: View {
    let asset: PHAsset
    @Environment(\.dismiss) private var dismiss
    @State private var scale = 1.0
    @GestureState private var zoom = 1.0
    @State private var drag: CGFloat = 0
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            AssetPreview(asset: asset).scaleEffect(scale * zoom).offset(y: drag)
                .gesture(MagnifyGesture().updating($zoom) { value, state, _ in state = value.magnification }
                    .onEnded { value in scale = min(5,max(1,scale*value.magnification)) })
                .onTapGesture(count: 2) { withAnimation { scale = scale > 1 ? 1 : 2 } }
                .simultaneousGesture(DragGesture(minimumDistance: 15).onChanged { value in
                    if scale <= 1 && abs(value.translation.height) > abs(value.translation.width) { drag = max(0, value.translation.height) }
                }.onEnded { value in
                    if scale <= 1 && value.translation.height > 85 && abs(value.translation.height) > abs(value.translation.width) { dismiss() }
                    else { withAnimation(.spring) { drag = 0 } }
                })
            Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.largeTitle).foregroundStyle(.white) }.padding()
        }
    }
}
