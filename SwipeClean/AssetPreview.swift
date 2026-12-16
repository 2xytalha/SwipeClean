import SwiftUI
import Photos
import AVKit
import AVFoundation

struct AssetPreview: View {
    let asset: PHAsset
    var thumbnail = false
    var cardMode = false
    var autoplay = false
    var onReady: (Bool) -> Void = { _ in }
    var passive = false
    @State private var image: UIImage?
    @State private var imageRevision: String?
    @State private var failed = false
    @State private var imageRequest: PHImageRequestID?
    @State private var cardSubscription: UUID?
    @State private var videoRequest: PHImageRequestID?
    @State private var player: AVPlayer?
    @State private var playing = false
    @State private var cardVideoPaused = false
    @State private var videoFailed = false
    @State private var generation = UUID()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("Dustlet.autoLoadCloudPreviews") private var autoLoadCloudPreviews = true

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(cardMode ? 1 : 0.92)
                if playing, let player {
                    if cardMode {
                        SwipeVideoLayer(player: player).allowsHitTesting(false)
                        Button {
                            if player.timeControlStatus == .playing { player.pause(); cardVideoPaused = true }
                            else {
                                let time = player.currentTime().seconds
                                let duration = player.currentItem?.duration.seconds ?? 0
                                if duration.isFinite && duration > 0 && time >= duration - 0.1 {
                                    player.seek(to: .zero)
                                }
                                player.play(); cardVideoPaused = false
                            }
                        } label: {
                            Image(systemName: cardVideoPaused ? "play.fill" : "pause.fill")
                                .font(.title2).padding(16).background(.ultraThinMaterial, in: Circle())
                        }.buttonStyle(.plain).foregroundStyle(.white)
                            .accessibilityLabel(cardVideoPaused ? Text("Play video") : Text("Pause"))
                    } else { VideoPlayer(player: player) }
                } else if let image = displayImage {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: thumbnail ? .fill : .fit)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else if failed {
                    VStack(spacing: 8) {
                        Image(systemName: "icloud.slash")
                        Text("Preview unavailable").font(.caption)
                        if !thumbnail && !passive {
                            Button(autoLoadCloudPreviews ? LocalizedStringKey("Retry") : LocalizedStringKey("Load from iCloud")) { load(size: geometry.size, allowNetwork: true) }
                        }
                    }.foregroundStyle(.white)
                } else {
                    ProgressView().tint(.white)
                }
                if !passive, asset.mediaType == .video, displayImage != nil, !playing {
                    if thumbnail {
                        Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(.white)
                    } else {
                        Button {
                            play(allowNetwork: true)
                        } label: {
                            Image(systemName: "play.fill").font(.title2)
                                .padding(18).background(.ultraThinMaterial, in: Circle())
                        }.buttonStyle(.plain).foregroundStyle(.white)
                        .accessibilityLabel("Play video")
                        .disabled(videoRequest != nil)
                    }
                }
                if videoFailed {
                    VStack { Spacer(); Text("Video unavailable").font(.caption).padding(8).background(.black.opacity(0.7), in: Capsule()).foregroundStyle(.white) }.padding()
                }
            }
            .clipped()
            .onAppear { load(size: geometry.size, allowNetwork: autoLoadCloudPreviews) }
            .onChange(of: autoLoadCloudPreviews) { _, value in load(size: geometry.size, allowNetwork: value) }
            .onChange(of: CardImageCache.revisionKey(asset)) { _, _ in load(size: geometry.size, allowNetwork: autoLoadCloudPreviews) }
            .onDisappear { cancel() }
            .onChange(of: scenePhase) { _, phase in if phase != .active { player?.pause() } }
        }
    }
    // A card can be constructed in the same frame in which it is promoted.
    // Read its own revision-keyed buffer directly, rather than showing a blank
    // frame while waiting for onAppear to subscribe.
    private var displayImage: UIImage? {
        if imageRevision == CardImageCache.revisionKey(asset), let image { return image }
        if cardMode { return CardImageCache.shared.cachedPreview(asset, allowNetwork: autoLoadCloudPreviews) }
        return nil
    }
    private func load(size: CGSize, allowNetwork: Bool = false) {
        cancel()
        let token = generation
        failed = false
        videoFailed = false
        imageRevision = CardImageCache.revisionKey(asset)
        image = cardMode ? CardImageCache.shared.cachedPreview(asset, allowNetwork: allowNetwork) : nil
        onReady(image != nil)
        if cardMode {
            cardSubscription = CardImageCache.shared.observe(asset, allowNetwork: allowNetwork) { result in
                guard generation == token else { return }
                if let result {
                    image = result; failed = false; onReady(true)
                    if !passive && autoplay && asset.mediaType == .video && !playing && videoRequest == nil && !videoFailed { play(allowNetwork: allowNetwork) }
                } else { failed = true; onReady(false) }
            }
            return
        }
        let options = CardImageCache.options(allowNetwork: allowNetwork)
        let scale = thumbnail ? 2.0 : 3.0
        let target = CGSize(width: min(2048, max(120, size.width * scale)), height: min(2048, max(120, size.height * scale)))
        imageRequest = PHImageManager.default().requestImage(for: asset, targetSize: target,
                      contentMode: thumbnail ? .aspectFill : .aspectFit, options: options) { result, info in
            DispatchQueue.main.async {
                guard generation == token, (info?[PHImageCancelledKey] as? Bool) != true else { return }
                if let result {
                    image = result
                    if (info?[PHImageResultIsDegradedKey] as? Bool) != true { onReady(true) }
                    if autoplay && asset.mediaType == .video && !playing && videoRequest == nil && !videoFailed { play(allowNetwork: allowNetwork) }
                } else if (info?[PHImageResultIsDegradedKey] as? Bool) != true {
                    failed = true
                }
            }
        }
    }
    private func play(allowNetwork: Bool = false) {
        videoFailed = false
        let token = generation
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = allowNetwork
        videoRequest = PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { item, _ in
            DispatchQueue.main.async {
                guard generation == token else { return }
                videoRequest = nil
                guard let item else { videoFailed = true; return }
                let p = AVPlayer(playerItem: item)
                player = p
                playing = true
                cardVideoPaused = false
                p.play()
            }
        }
    }
    private func cancel() {
        generation = UUID()
        if let cardSubscription { CardImageCache.shared.removeObserver(cardSubscription) }
        cardSubscription = nil
        if let imageRequest { PHImageManager.default().cancelImageRequest(imageRequest) }
        if let videoRequest { PHImageManager.default().cancelImageRequest(videoRequest) }
        imageRequest = nil
        videoRequest = nil
        player?.pause()
        player = nil
        playing = false
        cardVideoPaused = false
    }
}

/// Inline cards use a noninteractive video layer, avoiding AVKit's competing
/// scrub/pan recognizers. Full-screen playback keeps native VideoPlayer controls.
private struct SwipeVideoLayer: UIViewRepresentable {
    let player: AVPlayer
    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }
    func updateUIView(_ view: Surface, context: Context) { view.playerLayer.player = player }
    static func dismantleUIView(_ view: Surface, coordinator: ()) { view.playerLayer.player = nil }
}
