import SwiftUI
import Photos
import UIKit

// Gesture state is isolated here, so dragging never recomputes the library or dashboard.
struct SwipeDeck: View {
    let asset: PHAsset
    @ObservedObject var model: LibraryModel
    @State private var offset: CGFloat = 0
    @State private var ready = false
    @State private var committing = false

    var body: some View {
        VStack(spacing: 16) {
            swipeCard(asset)
            controls(asset)
        }
    }

    private func swipeCard(_ asset: PHAsset) -> some View {
        let id = asset.localIdentifier
        let canDelete = ready && !(model.protectFavorites && asset.isFavorite)
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 28).fill(.mint.opacity(0.12)).padding(7).offset(y: 8)
            ZStack(alignment: .bottomLeading) {
                AssetPreview(asset: asset, cardMode: true, onReady: { ready = $0 })
                .id(id)
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Image(systemName: asset.mediaType == .video ? "video.fill" : "photo.fill")
                        if asset.isFavorite { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                        Spacer()
                        if asset.mediaType == .video {
                            Text(Duration.seconds(asset.duration).formatted(.time(pattern: .minuteSecond)))
                        }
                    }
                    if let date = asset.creationDate { Text(date, format: .dateTime.day().month().year()).font(.headline) }
                    Text("\(asset.pixelWidth) × \(asset.pixelHeight)").font(.caption).foregroundStyle(.white.opacity(0.8))
                }.padding(18).foregroundStyle(.white).allowsHitTesting(false)
                if abs(offset) > 25 {
                    Text(offset > 0 ? "KEEP" : (canDelete ? "DELETE" : "PROTECTED"))
                        .font(.title2.bold()).foregroundStyle(offset > 0 ? .mint : .red)
                        .padding(12).background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding()
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.12)) }
            .offset(x: offset).rotationEffect(.degrees(Double(offset / 22)))
            .simultaneousGesture(DragGesture(minimumDistance: 18)
                 .onChanged { value in
                    guard !committing else { return }
                    if abs(value.translation.width) > abs(value.translation.height) {
                        offset = value.translation.width
                    }
                }
                .onEnded { value in
                    guard !committing else { return }
                    let horizontal = abs(value.translation.width) > abs(value.translation.height)
                    let projected = value.predictedEndTranslation.width
                    if horizontal && (value.translation.width > 90 || projected > 160) {
                        decide(asset, delete: false)
                    } else if horizontal && (value.translation.width < -90 || projected < -160) && canDelete {
                        decide(asset, delete: true)
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { offset = 0 }
                    }
                })
        }.frame(maxHeight: .infinity)
    }

    private func decide(_ asset: PHAsset, delete: Bool) {
        guard !committing, !delete || (ready && !(model.protectFavorites && asset.isFavorite)) else { return }
        committing = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.easeOut(duration: 0.18), completionCriteria: .logicallyComplete) {
            offset = delete ? -650 : 650
        } completion: {
            model.decide(asset, delete: delete)
            offset = 0
            committing = false
        }
    }

    private func controls(_ asset: PHAsset) -> some View {
        HStack(spacing: 30) {
            action("xmark", "Delete", color: .red) { decide(asset, delete: true) }
                .disabled(!ready || (model.protectFavorites && asset.isFavorite))
            action("arrow.uturn.backward", "Undo", color: .secondary) {
                model.undo()
            }.disabled(model.decisions.isEmpty)
            action("checkmark", "Keep", color: .mint) { decide(asset, delete: false) }
        }.disabled(committing)
    }

    private func action(_ icon: String, _ label: LocalizedStringKey, color: Color, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title2.weight(.semibold)).frame(width: 58, height: 58)
                    .foregroundStyle(color).background(color.opacity(0.13), in: Circle())
                Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
        }.buttonStyle(.plain).accessibilityLabel(Text(label))
    }
}
