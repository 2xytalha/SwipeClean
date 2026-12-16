import SwiftUI
import Photos
import UIKit
import UniformTypeIdentifiers

struct SwipeDeck: View {
    let asset: PHAsset
    @ObservedObject var model: LibraryModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("SwipeClean.reverse") private var reverse = false
    @AppStorage("SwipeClean.sensitivity") private var sensitivity = 90.0
    @AppStorage("SwipeClean.autoplay") private var autoplay = false
    @State private var offset: CGSize = .zero
    @State private var ready = false
    @State private var committing = false
    @State private var effect: Action? = nil
    @State private var burst = false
    @State private var preview = false
    @State private var compress = false
    @State private var mediaActions = false
    @State private var sourceNames: [String] = []
    @State private var hasRaw = false
    @State private var markAllowed = false
    @State private var exitTask: Task<Void, Never>?

    private enum Action {
        case keep, delete, favorite, unfavorite
        var color: Color {
            switch self { case .keep: Color.accentColor; case .delete: .red; case .favorite: .pink; case .unfavorite: .gray }
        }
        var icon: String {
            switch self { case .keep: "checkmark"; case .delete: "xmark"; case .favorite: "heart.fill"; case .unfavorite: "heart.slash" }
        }
    }
    private var canDelete: Bool { ready && markAllowed }
    private var direction: Action? {
        guard max(abs(offset.width),abs(offset.height)) > 14 else { return nil }
        if abs(offset.width) > abs(offset.height) {
            return (offset.width > 0) != reverse ? .keep : .delete
        }
        return offset.height < 0 ? (model.favorite(asset) ? nil : .favorite) : (model.favorite(asset) ? .unfavorite : nil)
    }
    private var intensity: CGFloat { effect != nil ? 1 : min(1, max(abs(offset.width),abs(offset.height))/100) }
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 26).fill(Color.accentColor.opacity(0.10)).padding(6).offset(y: 6)
                if let next = model.upcoming.dropFirst().first {
                    NextSwipeCard(asset: next)
                        .id(CardImageCache.revisionKey(next))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                ZStack(alignment: .bottomLeading) {
                    AssetPreview(asset: asset, cardMode: true, autoplay: autoplay, onReady: { ready = $0 })
                    LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom).allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: asset.mediaType == .video ? "video.fill" : "photo.fill")
                            if model.favorite(asset) { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                            Spacer()
                            if asset.mediaType == .video { Text(Duration.seconds(asset.duration).formatted(.time(pattern: .minuteSecond))) }
                            if model.scanResults.bestShots.contains(asset.localIdentifier) { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                        }
                        if let date = asset.creationDate { Text(date, format: .dateTime.day().month().year()).font(.headline) }
                        Text("≈ \(MediaSizing.format(MediaSizing.estimate(asset)))").font(.caption)
                        if !sourceNames.isEmpty {
                            Label(sourceNames.joined(separator: " · "), systemImage: "folder").font(.caption2).lineLimit(1)
                        } else if asset.mediaSubtypes.contains(.photoScreenshot) {
                            Label("Screenshots", systemImage: "iphone").font(.caption2)
                        } else if asset.mediaSubtypes.contains(.videoScreenRecording) {
                            Label("Screen recordings", systemImage: "record.circle").font(.caption2)
                        } else if asset.sourceType.contains(.typeiTunesSynced) {
                            Label("Synced media", systemImage: "arrow.triangle.2.circlepath").font(.caption2)
                        } else if asset.sourceType.contains(.typeCloudShared) {
                            Label("Shared library", systemImage: "person.2").font(.caption2)
                        } else {
                            Label("Photo library", systemImage: "photo.on.rectangle").font(.caption2)
                        }
                    }.padding(16).foregroundStyle(.white).allowsHitTesting(false)
                    if let action = effect ?? direction {
                        ZStack {
                            RoundedRectangle(cornerRadius: 26).strokeBorder(action.color.opacity(Double(intensity)), lineWidth: 5)
                            if action == .favorite && burst && !reduceMotion {
                                ForEach(0..<8) { i in
                                    Image(systemName: "heart.fill").font(.title2).foregroundStyle(.pink)
                                        .offset(x: cos(Double(i)*Double.pi/4)*82, y: sin(Double(i)*Double.pi/4)*82).opacity(0.75)
                                }
                            }
                            Image(systemName: action == .delete && !canDelete ? "lock.fill" : action.icon)
                                .font(.system(size: 76, weight: .bold)).foregroundStyle(action.color)
                                .shadow(color: .black.opacity(0.45), radius: 10)
                                .scaleEffect(reduceMotion ? 1 : max(0.25, intensity))
                        }.allowsHitTesting(false)
                    }
                }
                    .clipShape(RoundedRectangle(cornerRadius: 26))
                    .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.12)).allowsHitTesting(false) }
                    .overlay(alignment: .topTrailing) { cardActions }
                    .offset(offset).rotationEffect(.degrees(reduceMotion ? 0 : Double(offset.width/28)))
                    .simultaneousGesture(DragGesture(minimumDistance: 18)
                        .onChanged { value in
                            guard !committing else { return }
                            let t = value.translation
                            if abs(t.width) > abs(t.height) { offset = CGSize(width: t.width, height: t.height*0.12) }
                            else if (t.height < 0 && !model.favorite(asset)) || (t.height > 0 && model.favorite(asset)) { offset = CGSize(width: 0, height: t.height*0.45) }
                            else { offset = .zero }
                        }
                        .onEnded { value in
                            guard !committing else { return }
                            let t = value.translation
                            let p = value.predictedEndTranslation
                            if abs(t.width) > abs(t.height) && (abs(t.width) > sensitivity || abs(p.width) > sensitivity*1.8) {
                                perform((t.width > 0) != reverse ? .keep : .delete)
                            } else if abs(t.height) > abs(t.width) && (abs(t.height) > sensitivity || abs(p.height) > sensitivity*1.8) {
                                perform(t.height < 0 ? .favorite : .unfavorite)
                            } else { reset() }
                        })
                    .simultaneousGesture(TapGesture(count: 2).onEnded { if !committing { preview = true } })
            }.frame(maxHeight: .infinity).clipped()
            HStack(spacing: 7) {
                control("xmark", "Delete", .red, prominent: true) { perform(.delete) }.disabled(!canDelete)
                control("arrow.uturn.backward", "Undo", .secondary) { model.undo() }.disabled(model.decisions.isEmpty)
                if model.filter == .large {
                    control("arrow.down.right.and.arrow.up.left", "Compress", .secondary) { compress = true }.disabled(!ready || asset.mediaSubtypes.contains(.photoLive))
                }
                control("arrow.up.left.and.arrow.down.right", "Full screen", .secondary) { preview = true }
                control("checkmark", "Keep", Color.accentColor, prominent: true) { perform(.keep) }
            }.frame(maxWidth: .infinity).environment(\.layoutDirection, .leftToRight).disabled(committing)

        }
        .onDisappear { exitTask?.cancel() }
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
        .task(id: CardImageCache.revisionKey(asset)) {
            markAllowed = model.canMark(asset)
            let current = asset
            let metadata = await Task.detached(priority: .utility) {
                let albums = PHAssetCollection.fetchAssetCollectionsContaining(current, with: .album, options: nil)
                var names: [String] = []
                albums.enumerateObjects { album, _, _ in if let name = album.localizedTitle { names.append(name) } }
                let raw = PHAssetResource.assetResources(for: current).contains { UTType($0.uniformTypeIdentifier)?.conforms(to: .rawImage) == true }
                return (Array(Set(names)).sorted(), raw)
            }.value
            guard !Task.isCancelled else { return }
            sourceNames = metadata.0; hasRaw = metadata.1
        }
        .onChange(of: model.pending.count) { _, _ in markAllowed = model.canMark(asset) }
        .onChange(of: model.scanFinished) { _, _ in markAllowed = model.canMark(asset) }
        .onChange(of: model.scanProgress == nil) { _, _ in markAllowed = model.canMark(asset) }
        .onChange(of: model.protectFavorites) { _, _ in markAllowed = model.canMark(asset) }
        .onChange(of: model.favorite(asset)) { _, _ in markAllowed = model.canMark(asset) }
    }
    private var cardActions: some View {
        HStack(spacing: 8) {
            if ready && !markAllowed {
                Image(systemName: "lock.shield").font(.caption.weight(.semibold)).padding(10)
                    .background(.black.opacity(0.65), in: Circle()).foregroundStyle(.white)
                    .accessibilityLabel("Protected from marking")
            }
            if asset.mediaSubtypes.contains(.photoLive) || hasRaw {
                Button { mediaActions = true } label: {
                    Image(systemName: "ellipsis.circle.fill").font(.title2).foregroundStyle(.white)
                        .padding(8).background(.black.opacity(0.55), in: Circle())
                }.buttonStyle(.plain).accessibilityLabel("Media actions").disabled(committing)
            }
        }.padding(12)
    }
    private func reset() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.27, dampingFraction: 0.82)) { offset = .zero; effect = nil; burst = false }
    }
    private func perform(_ action: Action) {
        guard !committing, action != .delete || (canDelete && model.canMark(asset)) else { reset(); return }
        if (action == .favorite && model.favorite(asset)) || (action == .unfavorite && !model.favorite(asset)) { reset(); return }
        committing = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        effect = action
        if action == .keep || action == .delete {
            let sign: CGFloat = (action == .keep) != reverse ? 1 : -1
            if reduceMotion {
                finishHorizontal(action); return
            }
            // Animate only the outgoing card. The next card is already mounted
            // behind it. Do not reset the outgoing transform after promotion.
            withAnimation(.easeOut(duration: 0.16)) {
                offset = CGSize(width: sign * 650, height: offset.height * 0.25)
            }
            exitTask = Task { @MainActor in
                do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
                guard !Task.isCancelled else { return }
                finishHorizontal(action)
            }
        } else {
            Task {
                await model.changeFavorite(asset, to: action == .favorite)
                guard model.favorite(asset) == (action == .favorite) else { reset(); committing = false; return }
                withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.6)) { offset = .zero; burst = action == .favorite }
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 100 : 350))
                reset(); committing = false
            }
        }
    }
    private func finishHorizontal(_ action: Action) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            model.decide(asset, delete: action == .delete)
            // Only reset if the model rejected the action. On success the old
            // deck is removed at its offscreen position, not snapped back.
            if model.remaining.first?.localIdentifier == asset.localIdentifier {
                offset = .zero; effect = nil; committing = false
            }
        }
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
