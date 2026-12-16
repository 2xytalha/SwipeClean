import SwiftUI
import Photos
import UIKit
import AVKit
import ImageIO

struct MediaStudioView: View {
    @ObservedObject var model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "wand.and.stars").font(.system(size: 32, weight: .semibold))
                    Text("Media Studio").font(.largeTitle.bold())
                    Text("Create new copies. Your originals stay safe.").font(.subheadline)
                }.foregroundStyle(.white).padding(22).frame(maxWidth: .infinity, alignment: .leading)
                    .background(DustletBrand.indigo, in: RoundedRectangle(cornerRadius: 26))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(StudioTool.allCases) { tool in
                        NavigationLink {
                            StudioWorkspace(model: model, tool: tool)
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                Image(systemName: tool.symbol).font(.title2).foregroundStyle(DustletBrand.indigo)
                                Text(LocalizedStringKey(tool.title)).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            }.padding(16).frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22))
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(18)
        }.navigationTitle("Media Studio").navigationBarTitleDisplayMode(.inline)
            .background(Color(uiColor: .systemGroupedBackground))
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
    }
}

private struct StudioWorkspace: View {
    @ObservedObject var model: LibraryModel
    let tool: StudioTool
    @State private var selected: Set<String> = []
    @State private var settings = StudioSettings()
    @State private var showPicker = false
    @State private var outputs: [StudioOutput] = []
    @State private var failed: [String] = []
    @State private var saved: Set<UUID> = []
    @State private var busy = false
    @State private var saving = false
    @State private var completed = 0
    @State private var total = 0
    @State private var folder: URL?
    @State private var operation: Task<Void, Never>?
    @State private var comparison: StudioOutput?
    @State private var error: String?
    @State private var confirmSave = false
    @State private var rangePreview = false
    private var chosen: [PHAsset] { model.assets.filter { selected.contains($0.localIdentifier) && tool.accepts($0) } }
    private var duration: Double { max(0.1, chosen.first?.duration ?? 1) }
    private var locked: Bool { busy || saving }
    private var hasPhotos: Bool { chosen.isEmpty || chosen.contains { $0.mediaType == .image } }
    private var hasVideos: Bool { chosen.contains { $0.mediaType == .video } }
    var body: some View {
        List {
            Section {
                Button {
                    showPicker = true
                } label: {
                    HStack {
                        Label("Select media", systemImage: "photo.on.rectangle.angled")
                        Spacer()
                        Text(chosen.count.formatted()).foregroundStyle(.secondary)
                    }
                }.disabled(locked)
                if !chosen.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(chosen.prefix(20), id: \.localIdentifier) { asset in
                                AssetPreview(asset: asset, thumbnail: true).frame(width: 65, height: 65)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }
                Text(tool.single ? "Choose one item." : "Choose up to 20 items per batch.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Output settings") {
                if [.photoCompress, .targetSize, .photoConvert, .compare, .resize].contains(tool) && hasPhotos {
                    if tool == .photoConvert {
                        Picker("Image format", selection: $settings.format) {
                            ForEach(StudioFormat.allCases) { format in Text(verbatim: format.rawValue).tag(format) }
                        }
                    }
                    if tool != .photoConvert || settings.format != .png {
                        LabeledContent("Quality", value: settings.quality.formatted(.percent.precision(.fractionLength(0))))
                        Slider(value: $settings.quality, in: 0.1...1, step: 0.05)
                    }
                }
                if tool == .videoCompress || (tool == .compare && chosen.first?.mediaType == .video) {
                    Picker("Compression preset", selection: $settings.maxSide) {
                        Text("480p").tag(480); Text("720p").tag(1280); Text("1080p").tag(1920)
                    }
                } else if [.photoCompress, .targetSize, .videoConvert, .resize, .frame, .compare].contains(tool) {
                    Picker("Longest edge", selection: $settings.maxSide) {
                        ForEach([480, 720, 1080, 1280, 1920, 2560, 3840], id: \.self) { size in
                            Text("\(size) px").tag(size)
                        }
                    }
                }
                if tool == .targetSize {
                    LabeledContent("Target per item", value: MediaSizing.format(Int64(settings.targetMB * 1_000_000)))
                    Slider(value: $settings.targetMB, in: 0.25...100, step: 0.25)
                    Text("Best effort: the target may not be reached. Actual output sizes are shown.").font(.caption).foregroundStyle(.secondary)
                    if hasVideos { Text("Target video encoding uses H.264 and mixed stereo AAC audio when present. HDR and original audio tracks may not be preserved.").font(.caption).foregroundStyle(.secondary) }
                }
                if tool == .videoConvert || tool == .gif {
                    Picker("Frame rate", selection: $settings.fps) {
                        ForEach(tool == .gif ? [4, 6, 8, 10, 12] : [15, 24, 25, 30, 50, 60], id: \.self) { fps in
                            Text("\(fps) FPS").tag(fps)
                        }
                    }
                }
                if tool == .trim || tool == .gif {
                    LabeledContent("Start", value: seconds(settings.start))
                    Slider(value: $settings.start, in: 0...duration, step: 0.1)
                        .onChange(of: settings.start) { _, value in if settings.end < value { settings.end = value } }
                    LabeledContent("End", value: seconds(settings.end))
                    Slider(value: $settings.end, in: 0...duration, step: 0.1)
                        .onChange(of: settings.end) { _, value in if settings.start > value { settings.start = value } }
                    if tool == .gif { Text("GIF clips are limited to 10 seconds and 640 px.").font(.caption).foregroundStyle(.secondary) }
                    Button("Preview selected range") { rangePreview = true }.disabled(chosen.isEmpty || settings.end - settings.start < 0.1)
                }
                if tool == .frame {
                    LabeledContent("Frame time", value: seconds(settings.frameTime))
                    Slider(value: $settings.frameTime, in: 0...duration, step: 0.1)
                    Button("Preview selected frame") { rangePreview = true }.disabled(chosen.isEmpty)
                }
                Text("Copies may not preserve all original metadata. Live Photos use the separate still-photo tool.").font(.caption).foregroundStyle(.secondary)
            }.disabled(locked)
            Section {
                if busy {
                    ProgressView(value: Double(completed), total: Double(max(1, total)))
                    Text("Processed \(completed) / \(total)").font(.caption).foregroundStyle(.secondary)
                    Button("Cancel", role: .cancel) { operation?.cancel() }
                } else {
                    Button {
                        operation = Task { await run() }
                    } label: {
                        Label("Prepare copies", systemImage: "wand.and.stars")
                    }.disabled(chosen.isEmpty || locked || ((tool == .trim || tool == .gif) && settings.end - settings.start < 0.1))
                }
            }
            if !outputs.isEmpty {
                Section {
                    ForEach(outputs) { output in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                AssetPreview(asset: output.asset, thumbnail: true).frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 9))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(MediaSizing.format(output.bytes)).font(.headline)
                                    Text((output.originalBytes == nil ? "≈ " : "") + MediaSizing.format(output.originalEstimate))
                                        .font(.caption).foregroundStyle(.secondary)
                                    if let target = output.targetBytes {
                                        Text(output.bytes <= target ? "Target reached" : "Above target")
                                            .font(.caption.weight(.semibold)).foregroundStyle(output.bytes <= target ? Color.green : Color.orange)
                                    }
                                }
                                Spacer()
                                if saved.contains(output.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                            }
                            HStack {
                                Button { comparison = output } label: { Label("Compare", systemImage: "rectangle.split.2x1") }.buttonStyle(.bordered).disabled(locked)
                                ShareLink(item: output.url) { Label("Share", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered).disabled(locked)
                                Button { Task { await saveOne(output) } } label: { Image(systemName: saved.contains(output.id) ? "checkmark.circle.fill" : "square.and.arrow.down") }.buttonStyle(.bordered).disabled(locked || saved.contains(output.id)).accessibilityLabel("Save this copy")
                            }
                        }
                    }
                    Button("Save all copies") { confirmSave = true }.disabled(locked || outputs.allSatisfy { saved.contains($0.id) })
                    if saving { ProgressView() }
                } header: { Text("Results") } footer: { Text("Nothing is deleted. Save only the copies you want to keep.") }
            }
            if !failed.isEmpty {
                Section("Skipped or failed") {
                    ForEach(failed.indices, id: \.self) { index in Text(failed[index]).font(.footnote) }
                }
            }
        }.navigationTitle(Text(LocalizedStringKey(tool.title))).navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(locked)
            .interactiveDismissDisabled(locked)
            .sheet(isPresented: $showPicker) {
                StudioAssetPicker(assets: model.assets.filter(tool.accepts), selected: $selected, limit: tool.single ? 1 : 20)
            }
            .sheet(item: $comparison) { output in StudioComparison(output: output) }
            .sheet(isPresented: $rangePreview) {
                if let asset = chosen.first {
                    StudioRangePreview(asset: asset, start: tool == .frame ? settings.frameTime : settings.start, end: tool == .gif ? min(settings.end, settings.start + 10) : settings.end, frameOnly: tool == .frame)
                }
            }
            .onChange(of: selected) { _, _ in
                settings.start = 0; settings.end = duration; settings.frameTime = 0
                if tool == .gif { settings.end = min(10, duration); settings.fps = 8 }
            }
            .onAppear { if tool == .gif { settings.fps = 8 } }
            .onDisappear { if !locked { cleanFolder() } }
            .confirmationDialog("Save prepared copies to Photos?", isPresented: $confirmSave, titleVisibility: .visible) {
                Button("Save all copies") { Task { await saveAll() } }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Operation failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
    }
    private func seconds(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) + " s" }
    private func cleanFolder() {
        if let folder { try? FileManager.default.removeItem(at: folder) }
        folder = nil
    }
    @MainActor private func run() async {
        guard !locked else { return }
        let inputs = chosen
        guard !inputs.isEmpty else { return }
        let config = settings
        busy = true
        defer { busy = false; operation = nil }
        cleanFolder(); outputs = []; failed = []; saved = []; completed = 0; total = inputs.count
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("DustletStudio-" + UUID().uuidString, isDirectory: true)
        do { try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true); folder = path }
        catch { self.error = error.localizedDescription; return }
        for asset in inputs {
            if Task.isCancelled { break }
            let itemFolder = path.appendingPathComponent(UUID().uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: itemFolder, withIntermediateDirectories: true)
                let output = try await StudioEngine.process(asset, tool: tool, settings: config, folder: itemFolder)
                if Task.isCancelled { try? FileManager.default.removeItem(at: itemFolder); break }
                outputs.append(output)
            } catch {
                try? FileManager.default.removeItem(at: itemFolder)
                if Task.isCancelled { break }
                failed.append(error.localizedDescription)
            }
            completed += 1
        }
    }
    @MainActor private func saveOne(_ output: StudioOutput) async {
        guard !locked, !saved.contains(output.id) else { return }
        saving = true; defer { saving = false; model.reload() }
        do { try await StudioEngine.save(output); saved.insert(output.id) }
        catch { failed.append(error.localizedDescription) }
    }
    @MainActor private func saveAll() async {
        guard !locked else { return }
        saving = true; defer { saving = false; model.reload() }
        for output in outputs where !saved.contains(output.id) {
            do { try await StudioEngine.save(output); saved.insert(output.id) }
            catch { failed.append(error.localizedDescription) }
        }
    }
}

struct StudioAssetPicker: View {
    let assets: [PHAsset]
    @Binding var selected: Set<String>
    let limit: Int
    @Environment(\.dismiss) private var dismiss
    private var shown: [PHAsset] { assets }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                    ForEach(shown, id: \.localIdentifier) { asset in
                        let id = asset.localIdentifier
                        Button {
                            if selected.contains(id) { selected.remove(id) }
                            else if limit == 1 { selected = [id] }
                            else if selected.count < limit { selected.insert(id) }
                        } label: {
                            AssetPreview(asset: asset, thumbnail: true).frame(height: 110).clipped()
                                .overlay(alignment: .topTrailing) {
                                    Image(systemName: selected.contains(id) ? "checkmark.circle.fill" : "circle")
                                        .font(.title2).foregroundStyle(.white).shadow(radius: 3).padding(6)
                                }
                                .overlay { Rectangle().strokeBorder(selected.contains(id) ? DustletBrand.indigo : .clear, lineWidth: 3) }
                        }.buttonStyle(.plain)
                    }
                }.padding(4)
            }.navigationTitle("Select media").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Text("\(selected.count) / \(limit)").font(.subheadline) }
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                }
                .overlay { if shown.isEmpty { ContentUnavailableView("No media available", systemImage: "photo.on.rectangle") } }
        }
    }
}

private struct StudioComparison: View {
    let output: StudioOutput
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var originalImage: UIImage?
    @State private var loaded = false
    @State private var originalPlayer: AVPlayer?
    @State private var player: AVPlayer?
    @State private var showVideo = false
    @State private var videoError = false
    @State private var originalInfo: String?
    @State private var outputInfo: String?
    @State private var zoom: CGFloat = 1
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(spacing: 8) {
                            Text("Before").font(.headline)
                            ZStack {
                                Color.black
                                if showVideo, let originalPlayer { VideoPlayer(player: originalPlayer) }
                                else if let originalImage { Image(uiImage: originalImage).resizable().scaledToFit().scaleEffect(zoom).clipped() }
                                else { AssetPreview(asset: output.asset, thumbnail: true) }
                            }.frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 16))
                            Text((output.originalBytes == nil ? "≈ " : "") + MediaSizing.format(output.originalEstimate)).font(.subheadline)
                            if let originalInfo { Text(originalInfo).font(.caption).foregroundStyle(.secondary) }
                        }.frame(maxWidth: .infinity)
                        VStack(spacing: 8) {
                            Text("After").font(.headline)
                            ZStack {
                                Color.black
                                if showVideo, let player { VideoPlayer(player: player) }
                                else if let image { Image(uiImage: image).resizable().scaledToFit().scaleEffect(zoom).clipped() }
                                else if loaded { Image(systemName: "exclamationmark.triangle").foregroundStyle(.white) }
                                else { ProgressView().tint(.white) }
                            }.frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 16))
                            Text(MediaSizing.format(output.bytes)).font(.subheadline)
                            if let outputInfo { Text(outputInfo).font(.caption).foregroundStyle(.secondary) }
                        }.frame(maxWidth: .infinity)
                    }
                    if output.isVideo {
                        if showVideo {
                            HStack {
                                Button("Play both") { originalPlayer?.play(); player?.play() }.buttonStyle(.borderedProminent)
                                Button("Pause") { originalPlayer?.pause(); player?.pause() }.buttonStyle(.bordered)
                                Button("Restart") { originalPlayer?.seek(to: .zero); player?.seek(to: .zero) }.buttonStyle(.bordered)
                            }
                            Text("The original plays muted. Trimmed copies begin at their own start time.").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Button("Compare videos") { Task { await preparePlayback() } }.buttonStyle(.borderedProminent).disabled(!loaded)
                        }
                        if videoError { Text("Unable to prepare original video").font(.caption).foregroundStyle(.secondary) }
                    }
                    if !showVideo, image != nil, originalImage != nil {
                        LabeledContent("Comparison zoom", value: Double(zoom).formatted(.number.precision(.fractionLength(1))) + "×")
                        Slider(value: $zoom, in: 1...4, step: 0.1)
                        Text("Zoom uses preview images, not full-resolution pixel analysis.").font(.caption).foregroundStyle(.secondary)
                    }
                    if let original = output.originalBytes, original > 0 {
                        LabeledContent("Size difference", value: MediaSizing.format(original - output.bytes))
                    }
                    if output.originalBytes == nil { Text("The original size is estimated.").font(.caption).foregroundStyle(.secondary) }
                    if output.isGIF { Text("GIF preview shows a still frame. Share the file to view the animation.").font(.caption).foregroundStyle(.secondary) }
                    ShareLink(item: output.url) { Label("Share", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered)
                }.padding(16)
            }.navigationTitle("Quality comparison").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
        }.task { await load() }
            .onDisappear { player?.pause(); originalPlayer?.pause() }
    }
    @MainActor private func load() async {
        image = await StudioEngine.preview(output)
        if output.asset.mediaType == .video {
            if let source = try? await StudioEngine.avAsset(output.asset) {
                let generator = AVAssetImageGenerator(asset: source)
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 2048, height: 2048)
                if let frame = try? await generator.image(at: .zero).image { originalImage = UIImage(cgImage: frame) }
                originalInfo = await videoInfo(source)
            }
        } else {
            originalImage = await withCheckedContinuation { continuation in
                let options = PHImageRequestOptions()
                options.deliveryMode = .highQualityFormat
                options.isNetworkAccessAllowed = true
                PHImageManager.default().requestImage(for: output.asset, targetSize: CGSize(width: 2048, height: 2048), contentMode: .aspectFit, options: options) { image, info in
                    if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                    continuation.resume(returning: image)
                }
            }
            originalInfo = "\(output.asset.pixelWidth) × \(output.asset.pixelHeight)"
        }
        if output.isVideo { outputInfo = await videoInfo(AVURLAsset(url: output.url)) }
        else if let source = CGImageSourceCreateWithURL(output.url as CFURL, nil),
                let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int {
            outputInfo = "\(w) × \(h)"
        }
        loaded = true
    }
    private func videoInfo(_ asset: AVAsset) async -> String? {
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let size = try? await track.load(.naturalSize),
              let transform = try? await track.load(.preferredTransform),
              let fps = try? await track.load(.nominalFrameRate) else { return nil }
        let bounds = CGRect(origin: .zero, size: size).applying(transform).standardized
        guard bounds.width.isFinite, bounds.height.isFinite, fps.isFinite else { return nil }
        return "\(Int(bounds.width.rounded())) × \(Int(bounds.height.rounded())) · " + fps.formatted(.number.precision(.fractionLength(0...2))) + " FPS"
    }
    @MainActor private func preparePlayback() async {
        guard !showVideo else { return }
        do {
            let source = try await StudioEngine.avAsset(output.asset)
            let before = AVPlayer(playerItem: AVPlayerItem(asset: source))
            before.isMuted = true
            originalPlayer = before; player = AVPlayer(url: output.url); showVideo = true; videoError = false
        } catch { videoError = true }
    }
}

private struct StudioRangePreview: View {
    let asset: PHAsset
    let start: Double
    let end: Double
    let frameOnly: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var image: UIImage?
    @State private var endImage: UIImage?
    @State private var error = false
    @State private var loaded = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let image {
                        Text(frameOnly ? "Selected frame" : "Start").font(.headline)
                        Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    if !frameOnly, let endImage {
                        Text("End").font(.headline)
                        Image(uiImage: endImage).resizable().scaledToFit().frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    if let player, !frameOnly {
                        VideoPlayer(player: player).frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 18))
                        Button("Play selected range") {
                            player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { finished in
                                if finished { player.play() }
                            }
                        }.buttonStyle(.borderedProminent)
                        Text("Playback stops at the selected end.").font(.caption).foregroundStyle(.secondary)
                    }
                    if !loaded { ProgressView().frame(maxWidth: .infinity) }
                    if error { Text("Unable to prepare original video").foregroundStyle(.secondary) }
                }.padding(16)
            }.navigationTitle("Range preview").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
        }.task { await load() }.onDisappear { player?.pause() }
    }
    @MainActor private func load() async {
        defer { loaded = true }
        do {
            let av = try await StudioEngine.avAsset(asset)
            let duration = try await av.load(.duration).seconds
            guard duration.isFinite, duration > 0 else { throw StudioError.unavailable }
            let first = max(0, min(start, duration - 0.05))
            let generator = AVAssetImageGenerator(asset: av)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1200, height: 1200)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            image = UIImage(cgImage: try await generator.image(at: CMTime(seconds: first, preferredTimescale: 600)).image)
            if !frameOnly {
                let last = min(end, duration)
                let frameTime = max(first, min(last - 0.05, duration - 0.05))
                endImage = UIImage(cgImage: try await generator.image(at: CMTime(seconds: frameTime, preferredTimescale: 600)).image)
                let item = AVPlayerItem(asset: av)
                item.forwardPlaybackEndTime = CMTime(seconds: last, preferredTimescale: 600)
                let value = AVPlayer(playerItem: item)
                await value.seek(to: CMTime(seconds: first, preferredTimescale: 600)); player = value
            }
        } catch { self.error = true }
    }
}
