import SwiftUI
import UniformTypeIdentifiers
import CryptoKit
import AVFoundation
import AVKit
import UIKit

private enum FileToolError: LocalizedError {
    case access, changed, invalid, export
    var errorDescription: String? {
        switch self {
        case .access: AppLanguage.localized("Cannot access the selected folder")
        case .changed: AppLanguage.localized("An item changed. Refresh and review again.")
        case .invalid: AppLanguage.localized("The selected item is no longer available")
        case .export: AppLanguage.localized("Unable to export media")
        }
    }
}
private struct FileEntry: Identifiable, Sendable {
    let url: URL
    let bytes: Int64
    let modified: Date?
    let audio: Bool
    var id: URL { url }
    var name: String { url.lastPathComponent }
}
private struct FileScan: Sendable {
    var entries: [FileEntry] = []
    var duplicateGroups: [[FileEntry]] = []
    var skipped = 0
    var capped = false
}
private enum FolderScanner {
    static let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey, .contentTypeKey, .isDirectoryKey, .isPackageKey]
    static func entry(_ url: URL) throws -> FileEntry {
        let v = try url.resourceValues(forKeys: keys)
        guard v.isRegularFile == true, v.isSymbolicLink != true, let size = v.fileSize else { throw FileToolError.invalid }
        return FileEntry(url: url, bytes: Int64(size), modified: v.contentModificationDate, audio: v.contentType?.conforms(to: .audio) == true)
    }
    static func inside(_ url: URL, root: URL) -> Bool {
        let parent = root.resolvingSymlinksInPath().standardizedFileURL.path
        let child = url.resolvingSymlinksInPath().standardizedFileURL.path
        return child.hasPrefix(parent.hasSuffix("/") ? parent : parent + "/")
    }
    static func hash(_ url: URL) throws -> String {
        var coordinationError: NSError?
        var result: Result<String, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { file in
            result = Result {
                let handle = try FileHandle(forReadingFrom: file)
                defer { try? handle.close() }
                var digest = SHA256()
                while true {
                    try Task.checkCancellation()
                    let data = try handle.read(upToCount: 1_048_576) ?? Data()
                    if data.isEmpty { break }
                    digest.update(data: data)
                }
                return digest.finalize().map { String(format: "%02x", $0) }.joined()
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw FileToolError.access }
        return try result.get()
    }
    static func scan(_ root: URL, progress: @escaping (Double) async -> Void) async -> FileScan {
        var result = FileScan()
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in true }) else { return result }
        while let url = enumerator.nextObject() as? URL {
            if Task.isCancelled { return result }
            if result.entries.count >= 5000 { result.capped = true; break }
            guard inside(url, root: root) else { enumerator.skipDescendants(); result.skipped += 1; continue }
            if let value = try? url.resourceValues(forKeys: keys), value.isSymbolicLink == true { enumerator.skipDescendants(); result.skipped += 1; continue }
            if let item = try? entry(url) { result.entries.append(item) }
        }
        let buckets = Dictionary(grouping: result.entries.filter { $0.bytes > 0 }, by: \.bytes).values.filter { $0.count > 1 }
        let candidates = buckets.flatMap { $0 }
        var hashes: [String: [FileEntry]] = [:]
        for (index, item) in candidates.enumerated() {
            if Task.isCancelled { return result }
            do {
                let digest = try hash(item.url)
                let current = try entry(item.url)
                guard current.bytes == item.bytes, current.modified == item.modified else { result.skipped += 1; continue }
                hashes["\(item.bytes):" + digest, default: []].append(item)
            } catch { result.skipped += 1 }
            if index % 5 == 0 { await progress(Double(index+1)/Double(max(1,candidates.count))) }
        }
        result.duplicateGroups = hashes.values.filter { $0.count > 1 }.map { $0.sorted { $0.url.path < $1.url.path } }.sorted { ($0.first?.bytes ?? 0) > ($1.first?.bytes ?? 0) }
        result.entries.sort { $0.bytes > $1.bytes }
        await progress(1)
        return result
    }
    static func remove(_ item: FileEntry, root: URL) throws {
        guard inside(item.url, root: root) else { throw FileToolError.access }
        var coordinationError: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: item.url, options: .forDeleting, error: &coordinationError) { url in
            result = Result {
                guard inside(url, root: root) else { throw FileToolError.access }
                let current = try entry(url)
                guard current.bytes == item.bytes, current.modified == item.modified else { throw FileToolError.changed }
                try FileManager.default.removeItem(at: url)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw FileToolError.access }
        try result.get()
    }
    static func copy(_ item: FileEntry, root: URL) throws -> URL {
        guard inside(item.url, root: root) else { throw FileToolError.access }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DustletAudio-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(item.name)
        var coordinationError: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(readingItemAt: item.url, options: [], error: &coordinationError) { url in
            result = Result { try FileManager.default.copyItem(at: url, to: target) }
        }
        do {
            if let coordinationError { throw coordinationError }
            guard let result else { throw FileToolError.access }
            try result.get()
            return target
        } catch { try? FileManager.default.removeItem(at: folder); throw error }
    }
}
private enum FileMode: String, CaseIterable, Identifiable {
    case duplicates, large, audio
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self { case .duplicates: "Duplicate files"; case .large: "Large files"; case .audio: "Audio files" }
    }
}
struct FileStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var root: URL?
    @State private var hasScope = false
    @State private var importer = false
    @State private var mode: FileMode = .duplicates
    @State private var scan = FileScan()
    @State private var scanned = false
    @State private var busy = false
    @State private var progress: Double = 0
    @State private var minimumMB = 50.0
    @State private var marked = Set<URL>()
    @State private var confirm = false
    @State private var error: String?
    @State private var task: Task<Void, Never>?
    @State private var audio: FileEntry?
    private var items: [FileEntry] {
        switch mode {
        case .duplicates: scan.duplicateGroups.flatMap { $0 }
        case .large: scan.entries.filter { $0.bytes >= Int64(minimumMB * 1_000_000) }
        case .audio: scan.entries.filter(\.audio)
        }
    }
    private var uniqueItems: [FileEntry] {
        var seen = Set<URL>()
        return items.filter { seen.insert($0.url).inserted }
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { importer = true } label: { Label("Choose folder", systemImage: "folder") }.disabled(busy)
                    if let root { Text(root.lastPathComponent).font(.headline) }
                    Text("Only the folder you choose can be scanned. Hidden files, packages and symbolic links are skipped.").font(.caption).foregroundStyle(.secondary)
                    if busy {
                        ProgressView(value: progress)
                        Button("Cancel", role: .cancel) { task?.cancel() }
                    } else {
                        Button("Scan folder") { task = Task { await runScan() } }.disabled(root == nil)
                    }
                    if scanned {
                        LabeledContent("Files scanned", value: scan.entries.count.formatted())
                        LabeledContent("Skipped or unavailable", value: scan.skipped.formatted())
                        if scan.capped { Text("The scan is limited to 5,000 files.").font(.caption).foregroundStyle(.secondary) }
                    }
                }
                if scanned {
                    Section {
                        Picker("Media category", selection: $mode) { ForEach(FileMode.allCases) { Text($0.title).tag($0) } }
                            .onChange(of: mode) { _, _ in marked = [] }
                        if mode == .large {
                            LabeledContent("Minimum file size", value: MediaSizing.format(Int64(minimumMB * 1_000_000)))
                            Slider(value: $minimumMB, in: 5...500, step: 5).onChange(of: minimumMB) { _, _ in marked = [] }
                        }
                    }
                    if mode == .duplicates {
                        ForEach(scan.duplicateGroups.indices, id: \.self) { i in
                            Section("Identical content") {
                                ForEach(scan.duplicateGroups[i]) { item in row(item) }
                            }
                        }
                    } else {
                        Section { ForEach(uniqueItems) { item in row(item) } }
                    }
                    if uniqueItems.isEmpty { ContentUnavailableView("All caught up!", systemImage: "checkmark.seal") }
                    Section {
                        Text(MediaSizing.format(uniqueItems.filter { marked.contains($0.id) }.reduce(0) { $0 + $1.bytes }))
                        Button("Remove selected files", role: .destructive) { confirm = true }.disabled(marked.isEmpty || busy)
                        Text("File deletion may be permanent. Keep at least one copy of important files.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.navigationTitle("File Studio").toolbar { Button("Done") { dismiss() }.disabled(busy) }
                .interactiveDismissDisabled(busy)
                .fileImporter(isPresented: $importer, allowedContentTypes: [.folder]) { value in
                    do {
                        let url = try value.get()
                        guard url.startAccessingSecurityScopedResource() else { throw FileToolError.access }
                        releaseScope()
                        root = url; hasScope = true; scan = FileScan(); scanned = false; marked = []
                    } catch { self.error = error.localizedDescription }
                }
                .sheet(item: $audio) { item in
                    if let root { AudioWorkspace(item: item, root: root) }
                }
                .confirmationDialog("Permanently remove selected files?", isPresented: $confirm, titleVisibility: .visible) {
                    Button("Remove selected files", role: .destructive) { removeSelected() }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("Files are removed only from the selected folder. This cannot always be undone.") }
                .alert("Operation failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        }.onDisappear { if !busy { releaseScope() } }
    }
    private func row(_ item: FileEntry) -> some View {
        HStack {
            Button {
                if marked.contains(item.id) { marked.remove(item.id) } else { marked.insert(item.id) }
            } label: {
                HStack(alignment: .top) {
                    Image(systemName: marked.contains(item.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(DustletBrand.indigo)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).foregroundStyle(.primary).lineLimit(2)
                        Text(MediaSizing.format(item.bytes)).font(.caption).foregroundStyle(.secondary)
                        if let root {
                            Text(String(item.url.path.dropFirst(root.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                    Spacer()
                }
            }.buttonStyle(.plain)
            if item.audio { Button { audio = item } label: { Image(systemName: "waveform") }.buttonStyle(.borderless).accessibilityLabel("Edit audio") }
        }.disabled(busy)
    }
    private func releaseScope() {
        if hasScope { root?.stopAccessingSecurityScopedResource() }
        hasScope = false
    }
    @MainActor private func runScan() async {
        guard let root, hasScope, !busy else { return }
        busy = true; scanned = false; marked = []; progress = 0
        defer { busy = false; task = nil }
        let worker = Task.detached(priority: .utility) {
            await FolderScanner.scan(root) { value in await MainActor.run { progress = value } }
        }
        let result = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
        guard !Task.isCancelled else { return }
        scan = result; scanned = true
    }
    private func removeSelected() {
        guard let root, hasScope, !busy else { return }
        let selected = uniqueItems.filter { marked.contains($0.id) }
        // In duplicate mode always retain at least one member from each exact group.
        if mode == .duplicates && scan.duplicateGroups.contains(where: { $0.allSatisfy { marked.contains($0.id) } }) {
            error = AppLanguage.localized("Keep at least one file from each duplicate group"); return
        }
        busy = true
        let duplicateGroups = scan.duplicateGroups
        let checkDuplicates = mode == .duplicates
        task = Task {
            let failures = await Task.detached(priority: .utility) {
                var failures: [String] = []
                for item in selected {
                    do {
                        if checkDuplicates {
                            guard let group = duplicateGroups.first(where: { $0.contains { $0.id == item.id } }),
                                  let retained = group.first(where: { other in !selected.contains { $0.id == other.id } }),
                                  FolderScanner.inside(retained.url, root: root),
                                  try FolderScanner.hash(retained.url) == FolderScanner.hash(item.url) else { throw FileToolError.changed }
                        }
                        try FolderScanner.remove(item, root: root)
                    } catch { failures.append(item.name + ": " + error.localizedDescription) }
                }
                return failures
            }.value
            busy = false; marked = []; scanned = false; scan = FileScan()
            if !failures.isEmpty { error = failures.joined(separator: "\n") }
            await runScan()
        }
    }
}
private struct AudioWorkspace: View {
    let item: FileEntry
    let root: URL
    @Environment(\.dismiss) private var dismiss
    @State private var source: URL?
    @State private var output: URL?
    @State private var player: AVPlayer?
    @State private var duration = 0.1
    @State private var start = 0.0
    @State private var end = 0.1
    @State private var busy = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(item.name).font(.headline)
                    Text(MediaSizing.format(item.bytes)).foregroundStyle(.secondary)
                    if let player { VideoPlayer(player: player).frame(height: 110) }
                    if source != nil {
                        Button("Play audio") { player?.play() }
                        Button("Pause") { player?.pause() }
                        LabeledContent("Start", value: start.formatted(.number.precision(.fractionLength(1))) + " s")
                        Slider(value: $start, in: 0...duration).onChange(of: start) { _, v in if end < v { end = v } }
                        LabeledContent("End", value: end.formatted(.number.precision(.fractionLength(1))) + " s")
                        Slider(value: $end, in: 0...duration).onChange(of: end) { _, v in if start > v { start = v } }
                        Button("Prepare trimmed audio") { Task { await trim() } }.disabled(busy || end - start < 0.1)
                    }
                    if let output { ShareLink(item: output) { Label("Share", systemImage: "square.and.arrow.up") } }
                    if busy { ProgressView() }
                    Text("The trimmed audio is a new M4A file. The original is kept.").font(.caption).foregroundStyle(.secondary)
                }
            }.navigationTitle("Edit audio").toolbar { Button("Done") { dismiss() }.disabled(busy) }
                .interactiveDismissDisabled(busy)
                .task { await load() }
                .alert("Operation failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        }.onDisappear { player?.pause(); if let source { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) } }
    }
    @MainActor private func load() async {
        guard source == nil else { return }
        busy = true; defer { busy = false }
        do {
            let url = try await Task.detached(priority: .utility) { try FolderScanner.copy(item, root: root) }.value
            source = url
            let value = try await AVURLAsset(url: url).load(.duration).seconds
            guard value.isFinite, value > 0 else { throw FileToolError.invalid }
            duration = max(0.1, value); end = duration; player = AVPlayer(url: url)
        } catch { self.error = error.localizedDescription }
    }
    @MainActor private func trim() async {
        guard let source, !busy else { return }
        busy = true; defer { busy = false }
        player?.pause()
        let url = source.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".m4a")
        do {
            guard let exporter = AVAssetExportSession(asset: AVURLAsset(url: source), presetName: AVAssetExportPresetAppleM4A), exporter.supportedFileTypes.contains(.m4a) else { throw FileToolError.export }
            exporter.outputURL = url; exporter.outputFileType = .m4a
            exporter.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), duration: CMTime(seconds: end-start, preferredTimescale: 600))
            await exporter.export()
            guard exporter.status == .completed, (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) > 0 else { throw exporter.error ?? FileToolError.export }
            if let output { try? FileManager.default.removeItem(at: output) }; output = url
        } catch { try? FileManager.default.removeItem(at: url); self.error = error.localizedDescription }
    }
}
