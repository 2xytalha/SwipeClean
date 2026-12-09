import SwiftUI
import Photos
import UIKit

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

    private enum Action {
        case keep, delete, favorite, unfavorite
        var color: Color {
            switch self { case .keep: .mint; case .delete: .red; case .favorite: .pink; case .unfavorite: .gray }
        }
        var icon: String {
            switch self { case .keep: "checkmark"; case .delete: "xmark"; case .favorite: "heart.fill"; case .unfavorite: "heart.slash" }
        }
    }
    private var canDelete: Bool { ready && !(model.protectFavorites && model.favorite(asset)) }
    private var direction: Action? {
        guard max(abs(offset.width),abs(offset.height)) > 14 else { return nil }
        if abs(offset.width) > abs(offset.height) {
            return (offset.width > 0) != reverse ? .keep : .delete
        }
        return offset.height < 0 ? .favorite : .unfavorite
    }
    private var intensity: CGFloat { effect != nil ? 1 : min(1, max(abs(offset.width),abs(offset.height))/100) }
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 26).fill(.mint.opacity(0.10)).padding(6).offset(y: 6)
                ZStack(alignment: .bottomLeading) {
                    AssetPreview(asset: asset, cardMode: true, autoplay: autoplay, onReady: { ready = $0 })
                    LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom).allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: asset.mediaType == .video ? "video.fill" : "photo.fill")
                            if model.favorite(asset) { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                            Spacer()
                            if asset.mediaType == .video { Text(Duration.seconds(asset.duration).formatted(.time(pattern: .minuteSecond))) }
                        }
                        if let date = asset.creationDate { Text(date, format: .dateTime.day().month().year()).font(.headline) }
                        Text("\(asset.pixelWidth) × \(asset.pixelHeight) · ≈ \(MediaSizing.format(MediaSizing.estimate(asset)))").font(.caption)
                        if let location = asset.location { Text(String(format: "%.4f, %.4f", location.coordinate.latitude, location.coordinate.longitude)).font(.caption2) }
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
                }.clipShape(RoundedRectangle(cornerRadius: 26))
                    .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.12)) }
                    .offset(offset).rotationEffect(.degrees(reduceMotion ? 0 : Double(offset.width/28)))
                    .simultaneousGesture(DragGesture(minimumDistance: 18)
                        .onChanged { value in
                            guard !committing else { return }
                            let t = value.translation
                            offset = abs(t.width) > abs(t.height) ? CGSize(width: t.width, height: t.height*0.12) : CGSize(width: 0, height: t.height*0.45)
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
                    .onLongPressGesture(minimumDuration: 0.6) { if !committing { preview = true } }
            }.frame(maxHeight: .infinity)
            HStack(spacing: 12) {
                control("xmark", "Delete", .red) { perform(.delete) }.disabled(!canDelete)
                control("arrow.uturn.backward", "Undo", .secondary) { model.undo() }.disabled(model.decisions.isEmpty)
                control(model.favorite(asset) ? "heart.slash" : "heart", "Favorites", .pink) { perform(model.favorite(asset) ? .unfavorite : .favorite) }.disabled(model.favoriteBusy)
                control("checkmark", "Keep", .mint) { perform(.keep) }
                control("arrow.down.right.and.arrow.up.left", "Compress", .secondary) { compress = true }.disabled(!ready || asset.mediaSubtypes.contains(.photoLive))
            }.disabled(committing)
        }
        .fullScreenCover(isPresented: $preview) { ZoomPreview(asset: asset) }
        .sheet(isPresented: $compress) { CompressionView(asset: asset) { model.reload() } }
    }
    private func reset() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.27, dampingFraction: 0.82)) { offset = .zero; effect = nil; burst = false }
    }
    private func perform(_ action: Action) {
        guard !committing, action != .delete || canDelete else { reset(); return }
        committing = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        effect = action
        if action == .keep || action == .delete {
            let sign: CGFloat = (action == .keep) != reverse ? 1 : -1
            withAnimation(.easeOut(duration: reduceMotion ? 0.05 : 0.19), completionCriteria: .logicallyComplete) {
                offset = CGSize(width: sign * 650, height: 0)
            } completion: {
                model.decide(asset, delete: action == .delete)
                offset = .zero; effect = nil; committing = false
            }
        } else {
            Task {
                await model.changeFavorite(asset, to: action == .favorite)
                withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { offset = .zero; burst = action == .favorite }
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 100 : 350))
                reset(); committing = false
            }
        }
    }
    private func control(_ icon: String, _ label: LocalizedStringKey, _ color: Color, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: icon).font(.title2.weight(.semibold)).frame(width: 48, height: 48)
                .foregroundStyle(color).cleanGlass()
        }.buttonStyle(.plain).accessibilityLabel(Text(label))
    }
}
struct ZoomPreview: View {
    let asset: PHAsset
    @Environment(\.dismiss) private var dismiss
    @State private var scale = 1.0
    @GestureState private var zoom = 1.0
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            AssetPreview(asset: asset).scaleEffect(scale * zoom)
                .gesture(MagnifyGesture().updating($zoom) { value, state, _ in state = value.magnification }
                    .onEnded { value in scale = min(5,max(1,scale*value.magnification)) })
                .onTapGesture(count: 2) { withAnimation { scale = scale > 1 ? 1 : 2 } }
            Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.largeTitle).foregroundStyle(.white) }.padding()
        }
    }
}
