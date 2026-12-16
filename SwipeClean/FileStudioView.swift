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
    let identifier: String?
    var id: URL { url }
    var name: String { url.lastPathComponent }
}
private struct FileScan: Sendable {
    var entries: [FileEntry] = []
    var duplicateGroups: [[FileEntry]] = []
    var skipped = 0
    var capped = false
    var enumerationFailed = false
    var digests: [URL: String] = [:]
}
private enum FolderScanner {
    static let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey, .contentTypeKey, .isDirectoryKey, .isPackageKey, .fileResourceIdentifierKey]
    static func entry(_ url: URL) throws -> FileEntry {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        let v = try fresh.resourceValues(forKeys: keys)
        guard v.isRegularFile == true, v.isSymbolicLink != true, let size = v.fileSize else { throw FileToolError.invalid }
        return FileEntry(url: url, bytes: Int64(size), modified: v.contentModificationDate, audio: v.contentType?.conforms(to: .audio) == true, identifier: v.fileResourceIdentifier.map { String(describing: $0) })
    }
    static func inside(_ url: URL, root: URL) -> Bool {
        let parent = root.resolvingSymlinksInPath().standardizedFileURL.path
        let child = url.resolvingSymlinksInPath().standardizedFileURL.path
        return child.hasPrefix(parent.hasSuffix("/") ? parent : parent + "/")
    }
    static func unchanged(_ current: FileEntry, _ expected: FileEntry) -> Bool {
        current.bytes == expected.bytes && current.modified == expected.modified &&
        (expected.identifier == nil || current.identifier == expected.identifier)
    }
    private static func digest(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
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
    static func hash(_ url: URL) throws -> String {
        var coordinationError: NSError?
        var result: Result<String, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { file in
            result = Result {
                try digest(file)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw FileToolError.access }
        return try result.get()
    }
    static func scan(_ root: URL, progress: @escaping (Double) async -> Void) async -> FileScan {
        var result = FileScan()
        let fm = FileManager.default
        var enumerationErrors = 0
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in enumerationErrors += 1; return true }) else { result.enumerationFailed = true; return result }
        while let url = enumerator.nextObject() as? URL {
            if Task.isCancelled { return result }
            if result.entries.count >= 5000 { result.capped = true; break }
            guard inside(url, root: root) else { enumerator.skipDescendants(); result.skipped += 1; continue }
            if let value = try? url.resourceValues(forKeys: keys), value.isSymbolicLink == true { enumerator.skipDescendants(); result.skipped += 1; continue }
            do {
                let value = try url.resourceValues(forKeys: keys)
                if value.isPackage == true { enumerator.skipDescendants(); continue }
                if value.isDirectory == true { continue }
                result.entries.append(try entry(url))
            } catch { result.skipped += 1 }
        }
        result.skipped += enumerationErrors
        result.enumerationFailed = enumerationErrors > 0
        await progress(0.15)
        let buckets = Dictionary(grouping: result.entries.filter { $0.bytes > 0 }, by: \.bytes).values.filter { $0.count > 1 }
        let candidates = buckets.flatMap { $0 }
        var hashes: [String: [FileEntry]] = [:]
        for (index, item) in candidates.enumerated() {
            if Task.isCancelled { return result }
            do {
                let digest = try hash(item.url)
                let current = try entry(item.url)
                guard unchanged(current, item) else { result.skipped += 1; continue }
                result.digests[item.url] = digest
                hashes["\(item.bytes):" + digest, default: []].append(item)
            } catch { result.skipped += 1 }
            if index % 5 == 0 { await progress(0.15 + 0.85 * Double(index+1)/Double(max(1,candidates.count))) }
        }
        result.duplicateGroups = hashes.values.filter { $0.count > 1 }.map { $0.sorted { $0.url.path < $1.url.path } }.sorted { ($0.first?.bytes ?? 0) > ($1.first?.bytes ?? 0) }
        result.entries.sort { $0.bytes > $1.bytes }
        await progress(1)
        return result
    }
    static func scanSelected(_ files: [PickedURL], progress: @escaping (Double) async -> Void) async -> FileScan {
        var result = FileScan()
        var seen = Set<URL>()
        for file in files {
            if Task.isCancelled { return result }
            guard seen.insert(file.url.standardizedFileURL).inserted else { continue }
            do { result.entries.append(try entry(file.url)) }
            catch { result.skipped += 1 }
        }
        let candidates = Dictionary(grouping: result.entries.filter { $0.bytes > 0 }, by: \.bytes).values.filter { $0.count > 1 }.flatMap { $0 }
        var groups: [String: [FileEntry]] = [:]
        for (index, item) in candidates.enumerated() {
            if Task.isCancelled { return result }
            do {
                let digest = try hash(item.url)
                guard unchanged(try entry(item.url), item) else { throw FileToolError.changed }
                groups["\(item.bytes):" + digest, default: []].append(item)
            } catch { result.skipped += 1 }
            if index % 8 == 0 { await progress(Double(index + 1) / Double(max(1, candidates.count))) }
        }
        result.duplicateGroups = groups.values.filter { $0.count > 1 }.map { $0.sorted { $0.url.path < $1.url.path } }.sorted { ($0.first?.bytes ?? 0) > ($1.first?.bytes ?? 0) }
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
                guard unchanged(current, item) else { throw FileToolError.changed }
                try FileManager.default.removeItem(at: url)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw FileToolError.access }
        try result.get()
    }
    static func removeDuplicate(_ item: FileEntry, keeping retained: FileEntry, expectedHash: String, root: URL) throws {
        guard item.url != retained.url, inside(item.url, root: root), inside(retained.url, root: root) else { throw FileToolError.access }
        let coordinator = NSFileCoordinator()
        // Coordinate both resources together so cooperating providers cannot replace either between verification and removal.
        var coordinationError: NSError?
        var result: Result<Void, Error>?
        coordinator.coordinate(readingItemAt: retained.url, options: [], writingItemAt: item.url, options: .forDeleting, error: &coordinationError) { keepURL, removeURL in
            result = Result {
                try Task.checkCancellation()
                guard inside(keepURL, root: root), inside(removeURL, root: root),
                      keepURL.standardizedFileURL != removeURL.standardizedFileURL,
                      unchanged(try entry(keepURL), retained), unchanged(try entry(removeURL), item),
                      try digest(keepURL) == expectedHash, try digest(removeURL) == expectedHash,
                      unchanged(try entry(keepURL), retained), unchanged(try entry(removeURL), item) else { throw FileToolError.changed }
                try Task.checkCancellation()
                try FileManager.default.removeItem(at: removeURL)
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
            result = Result {
                guard inside(url, root: root), unchanged(try entry(url), item) else { throw FileToolError.changed }
                try FileManager.default.copyItem(at: url, to: target)
                guard unchanged(try entry(url), item), (try entry(target)).bytes == item.bytes else { throw FileToolError.changed }
            }
        }
        do {
            if let coordinationError { throw coordinationError }
            guard let result else { throw FileToolError.access }
            try result.get()
            return target
        } catch { try? FileManager.default.removeItem(at: folder); throw error }
    }
}
// Hold the security scope immediately inside the document picker callback.
private final class PickedURL: @unchecked Sendable {
    let url: URL
    let scoped: Bool
    init(_ url: URL) { self.url = url; scoped = url.startAccessingSecurityScopedResource() }
    deinit { if scoped { url.stopAccessingSecurityScopedResource() } }
}
private final class FolderLease: @unchecked Sendable {
    private let access: PickedURL
    var url: URL { access.url }
    init(_ access: PickedURL) throws {
        self.access = access
        var coordinationError: NSError?
        var readable = false
        NSFileCoordinator().coordinate(readingItemAt: access.url, options: .withoutChanges, error: &coordinationError) { folder in
            var fresh = folder
            fresh.removeAllCachedResourceValues()
            if let values = try? fresh.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isReadableKey]) {
                readable = values.isDirectory == true && values.isSymbolicLink != true && values.isReadable != false
            }
        }
        if let coordinationError { throw coordinationError }
        guard readable else { throw FileToolError.access }
        if !access.scoped {
            _ = try FileManager.default.contentsOfDirectory(at: access.url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        }
    }
}
private enum FilePickerKind: Equatable { case folder, files }

// Use a native UIKit presentation rather than embedding Files inside a SwiftUI sheet.
private struct DustletDocumentPicker: UIViewControllerRepresentable {
    @Binding var requested: FilePickerKind?
    let picked: (FilePickerKind, [PickedURL]) -> Void
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        return controller
    }
    func updateUIViewController(_ controller: UIViewController, context: Context) {
        let coordinator = context.coordinator
        coordinator.completed = { kind, urls in
            requested = nil
            picked(kind, urls)
        }
        guard let kind = requested, !coordinator.presenting else { return }
        coordinator.presenting = true
        DispatchQueue.main.async {
            guard controller.viewIfLoaded?.window != nil else {
                coordinator.presenting = false
                coordinator.completed?(kind, [])
                return
            }
            let types: [UTType] = kind == .folder ? [.folder] : [.data, .content]
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: types)
            picker.allowsMultipleSelection = kind == .files
            picker.delegate = coordinator
            picker.modalPresentationStyle = .formSheet
            coordinator.kind = kind
            coordinator.picker = picker
            controller.present(picker, animated: true)
            picker.presentationController?.delegate = coordinator
        }
    }
    final class Coordinator: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
        var presenting = false
        var kind: FilePickerKind = .folder
        var picker: UIDocumentPickerViewController?
        var completed: ((FilePickerKind, [PickedURL]) -> Void)?
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            finish(Array(urls.prefix(kind == .folder ? 1 : 500)).map(PickedURL.init))
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish([]) }
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish([]) }
        private func finish(_ urls: [PickedURL]) {
            guard presenting else { return }
            presenting = false
            picker = nil
            completed?(kind, urls)
        }
    }
}
private enum FileMode: String, CaseIterable, Identifiable {
    case all, duplicates, large, audio
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self { case .all: "All files"; case .duplicates: "Duplicate files"; case .large: "Large files"; case .audio: "Audio files" }
    }
}
struct FileStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var lease: FolderLease?
    private var root: URL? { lease?.url }
    @State private var removing = false
    @State private var cancelled = false
    @State private var pickerRequest: FilePickerKind?
    @State private var individualFiles: [PickedURL] = []
    private var individualMode: Bool { !individualFiles.isEmpty }
    @State private var choosingFolder = false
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
        case .all: scan.entries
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
                    DustletModuleHeader(symbol: "folder", title: "File Studio", subtitle: "Review files in folders you choose, and make audio copies.")
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                Section {
                    Button { pickerRequest = .folder } label: { Label(LocalizedStringKey(root == nil ? "Choose folder" : "Change folder"), systemImage: "folder.badge.plus") }.disabled(busy || choosingFolder || pickerRequest != nil)
                    Button { pickerRequest = .files } label: { Label("Choose individual files", systemImage: "doc.on.doc") }.disabled(busy || choosingFolder || pickerRequest != nil)
                    if individualMode {
                        Label("\(individualFiles.count) selected files", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(DustletBrand.indigo)
                        Text("Individual file mode is read-only. It checks selected files without deleting originals. A provider may download a file when it is opened.").font(.caption).foregroundStyle(.secondary)
                    }
                    if let root { Label(root.lastPathComponent, systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(DustletBrand.indigo) }
                    if choosingFolder { ProgressView("Opening selected folder…") }
                    Text("Open a folder in Files, then tap Open or Select. Some provider locations do not support folder access.").font(.caption).foregroundStyle(.secondary)
                    Text("Only the folder you choose can be scanned. Hidden files, packages and symbolic links are skipped.").font(.caption).foregroundStyle(.secondary)
                    if busy {
                        ProgressView(value: progress)
                        if !removing { Button("Cancel", role: .cancel) { cancelled = true; task?.cancel() }.disabled(cancelled) }
                        else { Text("Removing reviewed files…").font(.caption).foregroundStyle(.secondary) }
                    } else {
                        Button("Scan folder") { task = Task { await runScan() } }.disabled((root == nil && !individualMode) || choosingFolder)
                    }
                    if cancelled && !busy { Text("Scan cancelled. Scan again to get fresh results.").font(.caption).foregroundStyle(.secondary) }
                    if scanned {
                        if scan.enumerationFailed { Text("Some locations could not be read. Results may be incomplete.").font(.caption).foregroundStyle(.orange) }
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
                    if uniqueItems.isEmpty {
                        if scan.enumerationFailed || scan.skipped > 0 || scan.capped { ContentUnavailableView("No matches in scanned files", systemImage: "exclamationmark.magnifyingglass") }
                        else { ContentUnavailableView("All caught up!", systemImage: "checkmark.seal") }
                    }
                    Section {
                        if individualMode { Text(MediaSizing.format(uniqueItems.reduce(0) { $0 + $1.bytes })) }
                        else { Text(MediaSizing.format(uniqueItems.filter { marked.contains($0.id) }.reduce(0) { $0 + $1.bytes })) }
                        if !individualMode { Button("Remove selected files", role: .destructive) { confirm = true }.disabled(marked.isEmpty || busy || choosingFolder) }
                        if !individualMode { Text("File deletion may be permanent. Keep at least one copy of important files.").font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }.navigationTitle("File Studio").toolbar { Button("Done") { dismiss() }.disabled(busy || choosingFolder) }
                .interactiveDismissDisabled(busy || choosingFolder)
                .background {
                    DustletDocumentPicker(requested: $pickerRequest) { kind, urls in
                        guard !urls.isEmpty else { return }
                        if kind == .folder, let folder = urls.first {
                            choosingFolder = true
                            Task { await acceptFolder(folder) }
                        } else {
                            lease = nil; individualFiles = urls; mode = .all; scan = FileScan(); scanned = false; marked = []; cancelled = false
                        }
                    }.frame(width: 0, height: 0)
                }
                .sheet(item: $audio) { item in
                    if let lease { AudioWorkspace(item: item, lease: lease) }
                }
                .confirmationDialog("Permanently remove selected files?", isPresented: $confirm, titleVisibility: .visible) {
                    Button("Remove selected files", role: .destructive) { removeSelected() }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("Files are removed only from the selected folder. This cannot always be undone.") }
                .alert("Operation failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        }
    }
    private func row(_ item: FileEntry) -> some View {
        HStack {
            Button {
                guard !individualMode else { return }
                if marked.contains(item.id) { marked.remove(item.id) } else { marked.insert(item.id) }
            } label: {
                HStack(alignment: .top) {
                    Image(systemName: individualMode ? "doc" : marked.contains(item.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(DustletBrand.indigo)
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
            if item.audio && !individualMode { Button { audio = item } label: { Image(systemName: "waveform") }.buttonStyle(.borderless).accessibilityLabel("Edit audio") }
        }.disabled(busy || choosingFolder)
    }
    @MainActor private func acceptFolder(_ url: PickedURL) async {
        defer { choosingFolder = false }
        do {
            let newLease = try await Task.detached(priority: .userInitiated) { try FolderLease(url) }.value
            lease = newLease; individualFiles = []; scan = FileScan(); scanned = false; marked = []; cancelled = false
            choosingFolder = false
            task = Task { await runScan() }
        } catch {
            self.error = AppLanguage.localized("Cannot access the selected folder") + "\n" + error.localizedDescription
        }
    }
    @MainActor private func runScan() async {
        guard !busy, lease != nil || individualMode else { return }
        let folder = lease
        let files = individualFiles
        busy = true; scanned = false; marked = []; progress = 0; cancelled = false
        defer { busy = false; task = nil }
        let worker = Task.detached(priority: .utility) {
            if let folder { return await FolderScanner.scan(folder.url) { value in await MainActor.run { progress = value } } }
            return await FolderScanner.scanSelected(files) { value in await MainActor.run { progress = value } }
        }
        let result = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
        guard !Task.isCancelled else { return }
        scan = result; scanned = true
    }
    private func removeSelected() {
        guard let lease, !busy, !individualMode else { return }
        let selected = uniqueItems.filter { marked.contains($0.id) }
        // In duplicate mode always retain at least one member from each exact group.
        if scan.duplicateGroups.contains(where: { $0.allSatisfy { marked.contains($0.id) } }) {
            error = AppLanguage.localized("Keep at least one file from each duplicate group"); return
        }
        busy = true; removing = true; progress = 0
        let duplicateGroups = scan.duplicateGroups
        let digests = scan.digests
        let selectedIDs = Set(selected.map(\.id))
        task = Task {
            let failures = await Task.detached(priority: .utility) {
                var failures: [String] = []
                for (index, item) in selected.enumerated() {
                    do {
                        if let group = duplicateGroups.first(where: { $0.contains { $0.id == item.id } }) {
                            guard let retained = group.first(where: { !selectedIDs.contains($0.id) }),
                                  let digest = digests[item.url], digests[retained.url] == digest else { throw FileToolError.changed }
                            try FolderScanner.removeDuplicate(item, keeping: retained, expectedHash: digest, root: lease.url)
                        } else { try FolderScanner.remove(item, root: lease.url) }
                    } catch { failures.append(item.name + ": " + error.localizedDescription) }
                    await MainActor.run { progress = Double(index + 1) / Double(max(1, selected.count)) }
                }
                return failures
            }.value
            busy = false; removing = false; marked = []; scanned = false; scan = FileScan()
            if !failures.isEmpty { error = failures.joined(separator: "\n") }
            await runScan()
        }
    }
}
private struct AudioWorkspace: View {
    let item: FileEntry
    let lease: FolderLease
    @Environment(\.dismiss) private var dismiss
    @State private var source: URL?
    @State private var output: URL?
    @State private var player: AVPlayer?
    @State private var duration = 0.1
    @State private var start = 0.0
    @State private var end = 0.1
    @State private var outputDuration: Double?
    @State private var outputBytes: Int64?
    @State private var busy = false
    @State private var error: String?
    @State private var operation: Task<Void, Never>?
    @State private var sampleTask: Task<Void, Never>?
    private var length: Double { max(0, end - start) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(item.name).font(.headline)
                    Text(MediaSizing.format(item.bytes)).foregroundStyle(.secondary)
                    if let player { VideoPlayer(player: player).frame(height: 110) }
                    if source != nil {
                        LabeledContent("Original duration", value: seconds(duration))
                        HStack {
                            Button("Play audio") { playOriginal(range: false) }.buttonStyle(.bordered).disabled(busy)
                            Button("Pause") { player?.pause() }.buttonStyle(.bordered)
                        }
                        LabeledContent("Start", value: seconds(start))
                        Slider(value: $start, in: 0...duration)
                            .disabled(busy)
                            .onChange(of: start) { _, v in if end < v { end = v }; resetPlayback() }
                        LabeledContent("End", value: seconds(end))
                        Slider(value: $end, in: 0...duration)
                            .disabled(busy)
                            .onChange(of: end) { _, v in if start > v { start = v }; resetPlayback() }
                        LabeledContent("Selected duration", value: seconds(length))
                        Button("Play selected range") { playOriginal(range: true) }.disabled(length < 0.1 || busy)
                        Button("Reset range") { start = 0; end = duration; resetPlayback() }.disabled(busy)
                        Button("Prepare trimmed audio") { operation = Task { await trim() } }.disabled(busy || length < 0.1)
                    }
                    if busy { ProgressView() }
                    if operation != nil { Button("Cancel", role: .cancel) { operation?.cancel() } }
                    Text("The trimmed audio is a new M4A file. The original is kept.").font(.caption).foregroundStyle(.secondary)
                }.disabled(busy && operation == nil)
                if let output {
                    Section("Results") {
                        if let outputDuration { LabeledContent("Output duration", value: seconds(outputDuration)) }
                        if let outputBytes { LabeledContent("Output size", value: MediaSizing.format(outputBytes)) }
                        Button("Play trimmed audio") { playOutput(output) }.disabled(busy)
                        ShareLink(item: output) { Label("Share", systemImage: "square.and.arrow.up") }.disabled(busy)
                        Text("The result is a separate temporary copy. Share or save it before closing this screen.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.navigationTitle("Edit audio").toolbar { Button("Done") { dismiss() }.disabled(busy) }
                .interactiveDismissDisabled(busy)
                .task { await load() }
                .alert("Operation failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        }.onDisappear {
            sampleTask?.cancel(); player?.pause()
            if let source { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) }
        }
    }
    private func seconds(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) + " s" }
    @MainActor private func resetPlayback() {
        sampleTask?.cancel()
        player?.pause()
    }
    @MainActor private func playOriginal(range: Bool) {
        guard let source, !busy else { return }
        resetPlayback()
        let item = AVPlayerItem(url: source)
        if range { item.forwardPlaybackEndTime = CMTime(seconds: end, preferredTimescale: 600) }
        let value = AVPlayer(playerItem: item)
        player = value
        let time = CMTime(seconds: range ? start : 0, preferredTimescale: 600)
        sampleTask = Task {
            await value.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
            if !Task.isCancelled { value.play() }
        }
    }
    @MainActor private func playOutput(_ url: URL) {
        resetPlayback()
        let value = AVPlayer(url: url)
        player = value; value.play()
    }
    @MainActor private func load() async {
        guard source == nil else { return }
        busy = true; defer { busy = false }
        do {
            let url = try await Task.detached(priority: .utility) { try FolderScanner.copy(item, root: lease.url) }.value
            let asset = AVURLAsset(url: url)
            do {
                let value = try await asset.load(.duration).seconds
                guard value.isFinite, value >= 0.1, !((try await asset.loadTracks(withMediaType: .audio)).isEmpty) else { throw FileToolError.invalid }
                source = url; duration = value; end = value; player = AVPlayer(url: url)
            } catch { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()); throw error }
        } catch { self.error = error.localizedDescription }
    }
    @MainActor private func trim() async {
        guard let source, !busy, length >= 0.1 else { operation = nil; return }
        busy = true; defer { busy = false; operation = nil }
        resetPlayback()
        let clipStart = start, clipLength = length
        let url = source.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".m4a")
        do {
            guard let exporter = AVAssetExportSession(asset: AVURLAsset(url: source), presetName: AVAssetExportPresetAppleM4A), exporter.supportedFileTypes.contains(.m4a) else { throw FileToolError.export }
            exporter.outputURL = url; exporter.outputFileType = .m4a
            exporter.timeRange = CMTimeRange(start: CMTime(seconds: clipStart, preferredTimescale: 600), duration: CMTime(seconds: clipLength, preferredTimescale: 600))
            await withTaskCancellationHandler(operation: { await exporter.export() }, onCancel: { exporter.cancelExport() })
            try Task.checkCancellation()
            guard exporter.status == .completed, let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes > 0 else { throw exporter.error ?? FileToolError.export }
            let asset = AVURLAsset(url: url)
            let actual = try await asset.load(.duration).seconds
            guard actual.isFinite, actual > 0, abs(actual - clipLength) <= 0.15, !((try await asset.loadTracks(withMediaType: .audio)).isEmpty) else { throw FileToolError.export }
            if let output { try? FileManager.default.removeItem(at: output) }
            output = url; outputDuration = actual; outputBytes = Int64(bytes)
        } catch {
            try? FileManager.default.removeItem(at: url)
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}
