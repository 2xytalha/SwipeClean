import SwiftUI
import Photos
import UIKit
import AVKit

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
    private var chosen: [PHAsset] { model.assets.filter { selected.contains($0.localIdentifier) && tool.accepts($0) } }
    private var duration: Double { max(0.1, chosen.first?.duration ?? 1) }
    private var locked: Bool { busy || saving }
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
                if [.photoCompress, .targetSize, .photoConvert, .compare, .resize].contains(tool) {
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
                }
                if tool == .frame {
                    LabeledContent("Frame time", value: seconds(settings.frameTime))
                    Slider(value: $settings.frameTime, in: 0...duration, step: 0.1)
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
                                Button { comparison = output } label: { Label("Compare", systemImage: "rectangle.split.2x1") }.buttonStyle(.bordered)
                                ShareLink(item: output.url) { Label("Share", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered)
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
    private func seconds(_ value: Double) -> String { Duration.seconds(value).formatted(.time(pattern: .minuteSecond)) }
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
            do {
                let output = try await StudioEngine.process(asset, tool: tool, settings: config, folder: path)
                if Task.isCancelled { try? FileManager.default.removeItem(at: output.url); break }
                outputs.append(output)
            } catch {
                if Task.isCancelled { break }
                failed.append(error.localizedDescription)
            }
            completed += 1
        }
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
    @State private var loaded = false
    @State private var player: AVPlayer?
    @State private var showVideo = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(spacing: 8) {
                            Text("Before").font(.headline)
                            AssetPreview(asset: output.asset).frame(height: 210).clipShape(RoundedRectangle(cornerRadius: 16))
                            Text((output.originalBytes == nil ? "≈ " : "") + MediaSizing.format(output.originalEstimate)).font(.subheadline)
                        }.frame(maxWidth: .infinity)
                        VStack(spacing: 8) {
                            Text("After").font(.headline)
                            ZStack {
                                Color.black
                                if showVideo, let player { VideoPlayer(player: player) }
                                else if let image { Image(uiImage: image).resizable().scaledToFit() }
                                else if loaded { Image(systemName: "exclamationmark.triangle").foregroundStyle(.white) }
                                else { ProgressView().tint(.white) }
                            }.frame(height: 210).clipShape(RoundedRectangle(cornerRadius: 16))
                            Text(MediaSizing.format(output.bytes)).font(.subheadline)
                        }.frame(maxWidth: .infinity)
                    }
                    if output.isVideo {
                        Button("Play output video") {
                            player = AVPlayer(url: output.url); showVideo = true; player?.play()
                        }.buttonStyle(.borderedProminent)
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
        }.task { image = await StudioEngine.preview(output); loaded = true }
            .onDisappear { player?.pause() }
    }
}
