import SwiftUI
import Photos
import AVFoundation
import UIKit

struct CompressionView: View {
    let asset: PHAsset
    var canRemoveOriginal: Bool
    var onSaved: (Bool) -> Void
    @State private var keepOriginal = true
    @Environment(\.dismiss) private var dismiss
    @State private var quality = 1
    @State private var busy = false
    @State private var output: URL?
    @State private var originalBytes: Int64?
    @State private var resultBytes: Int64 = 0
    @State private var error: String?
    @State private var saved = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Compression creates a separate copy. Some metadata may not be preserved.").font(.footnote)
                    Picker("Quality", selection: $quality) {
                        Text("High").tag(0)
                        Text("Balanced").tag(1)
                        Text("Small").tag(2)
                    }.disabled(busy || output != nil)
                    LabeledContent("Original size", value: originalBytes.map { MediaSizing.format($0) } ?? "≈ " + MediaSizing.format(MediaSizing.estimate(asset)))
                    if output != nil {
                        LabeledContent("Compressed size", value: MediaSizing.format(resultBytes))
                        if let originalBytes { LabeledContent("Size difference", value: MediaSizing.format(originalBytes - resultBytes)) }
                    }
                }
                if let output {
                    Section {
                        ShareLink(item: output) { Label("Preview or share copy", systemImage: "square.and.arrow.up") }
                        Toggle("Keep original", isOn: $keepOriginal).disabled(busy || saved || !canRemoveOriginal || originalBytes == nil || originalBytes.map { resultBytes >= $0 } == true)
                        if !canRemoveOriginal { Text("Favorite protection keeps this original safe.").font(.caption).foregroundStyle(.secondary) }
                        if !keepOriginal { Text("The original will be marked for deletion only after the copy is saved. Confirm deletion in the review list.").font(.caption).foregroundStyle(.secondary) }
                        if let originalBytes, resultBytes >= originalBytes { Text("The copy is not smaller than the original. The original will be kept.").font(.caption).foregroundStyle(.secondary) }
                        Button("Save compressed copy") { Task { await save(output) } }.disabled(busy || saved)
                        if saved { Text("Copy saved").foregroundStyle(.green) }
                    }
                } else {
                    Button("Prepare compressed copy") { Task { await prepare() } }.disabled(busy)
                }
                if busy { ProgressView() }
                if let error { Text(error).foregroundStyle(.red) }
            }.navigationTitle("Compress")
                .toolbar { Button("Done") { dismiss() }.disabled(busy) }
                .interactiveDismissDisabled(busy)
                .onDisappear { if let output { try? FileManager.default.removeItem(at: output) } }
        }
    }
    private func prepare() async {
        busy = true; error = nil
        defer { busy = false }
        do {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(asset.mediaType == .video ? "mp4" : "jpg")
            do {
                if asset.mediaType == .video {
                    let avAsset: AVAsset = try await withCheckedThrowingContinuation { continuation in
                        let options = PHVideoRequestOptions(); options.isNetworkAccessAllowed = true
                        PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { av, _, _ in
                            if let av { continuation.resume(returning: av) }
                            else { continuation.resume(throwing: CompressionError.unavailable) }
                        }
                    }
                    if let urlAsset = avAsset as? AVURLAsset { originalBytes = (try? urlAsset.url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) }
                    let preset = quality == 0 ? AVAssetExportPreset1920x1080 : quality == 1 ? AVAssetExportPreset1280x720 : AVAssetExportPreset640x480
                    guard let exporter = AVAssetExportSession(asset: avAsset, presetName: preset), exporter.supportedFileTypes.contains(.mp4) else { throw CompressionError.unavailable }
                    exporter.outputURL = file; exporter.outputFileType = .mp4; exporter.shouldOptimizeForNetworkUse = true
                    await exporter.export()
                    guard exporter.status == .completed else { throw exporter.error ?? CompressionError.unavailable }
                } else {
                    let data: Data = try await withCheckedThrowingContinuation { continuation in
                        let options = PHImageRequestOptions(); options.isNetworkAccessAllowed = true; options.deliveryMode = .highQualityFormat
                        PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                            if let data { continuation.resume(returning: data) } else { continuation.resume(throwing: CompressionError.unavailable) }
                        }
                    }
                    originalBytes = Int64(data.count)
                    let q = quality
                    let result = await Task.detached(priority: .userInitiated) { () -> Data? in
                        guard let image = UIImage(data: data) else { return nil }
                        let limit: CGFloat = q == 0 ? 3000 : q == 1 ? 2000 : 1200
                        let ratio = min(1, limit / max(image.size.width, image.size.height))
                        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
                        let size = CGSize(width: max(1,image.size.width*ratio), height: max(1,image.size.height*ratio))
                        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: q == 0 ? 0.85 : q == 1 ? 0.65 : 0.45) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
                    }.value
                    guard let result else { throw CompressionError.unavailable }
                    try result.write(to: file)
                }
                resultBytes = Int64(try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
                output = file
            } catch { try? FileManager.default.removeItem(at: file); throw error }
        } catch { self.error = error.localizedDescription }
    }
    private func save(_ file: URL) async {
        busy = true
        defer { busy = false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                if asset.mediaType == .video { PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: file) }
                else { PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: file) }
            }
            saved = true
            let remove = !keepOriginal && canRemoveOriginal && (originalBytes.map { resultBytes < $0 } ?? false)
            onSaved(remove)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
enum CompressionError: LocalizedError {
    case unavailable
    var errorDescription: String? { NSLocalizedString("Unable to prepare compressed copy", comment: "") }
}
