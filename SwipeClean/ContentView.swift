import SwiftUI
import Photos
import UIKit

struct ContentView: View {
    @StateObject private var model = LibraryModel()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("protectFavorites") private var protectFavorites = true
    @State private var showReview = false
    @State private var showSettings = false
    @State private var reset = false
    @State private var offset: CGFloat = 0
    @State private var readyID: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if model.authorized {
                    dashboard
                    if let asset = model.remaining.first {
                        swipeCard(asset)
                        controls(asset)
                    } else {
                        Spacer()
                        ContentUnavailableView("All caught up!", systemImage: "checkmark.seal", description: Text("Choose another filter or review your deletion list."))
                        Spacer()
                    }
                    reviewButton
                } else {
                    Spacer()
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 64)).foregroundStyle(.mint)
                    Text("Make space for what matters.").font(.largeTitle.bold()).multilineTextAlignment(.center)
                    Text("Swipe left to mark, right to keep. Nothing is deleted until you confirm.").multilineTextAlignment(.center).foregroundStyle(.secondary)
                    Button {
                        if model.authorization == .notDetermined {
                            Task { await model.requestAccess() }
                        } else if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Text(model.authorization == .notDetermined ? "Allow photo access" : "Open Settings")
                            .frame(maxWidth: .infinity).padding(8)
                    }.buttonStyle(.borderedProminent)
                    Spacer()
                }
            }
            .padding(20)
            .navigationTitle("SwipeClean")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Image(systemName: "sparkles").foregroundStyle(.mint)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showReview) { ReviewView(model: model) }
            .sheet(isPresented: $showSettings) { settings }
            .onAppear { model.protectFavorites = protectFavorites }
            .onChange(of: protectFavorites) { _, value in model.protectFavorites = value }
            .onChange(of: scenePhase) { _, phase in if phase == .active { model.reload() } }
            .alert("Unable to delete", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
                Button("OK") { model.error = nil }
            } message: { Text(model.error ?? "") }
            .alert("Deletion complete", isPresented: Binding(get: { model.deletedCount != nil }, set: { if !$0 { model.deletedCount = nil } })) {
                Button("OK") { model.deletedCount = nil }
            } message: {
                Text("Items moved to Recently Deleted. Empty that album in Photos to reclaim storage immediately.")
            }
        }
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("YOUR LIBRARY").font(.caption.weight(.semibold)).tracking(2).foregroundStyle(.secondary)
                    Text("\(model.remaining.count) left").font(.title.bold()).contentTransition(.numericText())
                }
                Spacer()
                Menu {
                    Picker("Media", selection: $model.filter) {
                        ForEach(MediaFilter.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Month", selection: $model.month) {
                        Text("All months").tag(nil as String?)
                        ForEach(model.months, id: \.self) { month in
                            Text(model.monthLabel(month)).tag(Optional(month))
                        }
                    }
                } label: {
                    Label("Filter", systemImage: "slider.horizontal.3").font(.subheadline.weight(.semibold))
                        .padding(12).cleanGlass()
                }
            }
            ProgressView(value: Double(model.reviewedCount), total: Double(max(1, model.filtered.count)))
            HStack {
                Text("\(model.reviewedCount) / \(model.filtered.count)")
                Spacer()
                Text(model.filter.title)
                if let month = model.month { Text(model.monthLabel(month)) }
            }.font(.caption).foregroundStyle(.secondary)
            if model.authorization == .limited {
                Text("Limited access — manage photo permissions in Settings.").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func swipeCard(_ asset: PHAsset) -> some View {
        let id = asset.localIdentifier
        let canDelete = readyID == id && !(model.protectFavorites && asset.isFavorite)
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 28).fill(.mint.opacity(0.12)).padding(7).offset(y: 8)
            ZStack(alignment: .bottomLeading) {
                AssetPreview(asset: asset, onReady: { ready in
                    if model.remaining.first?.localIdentifier == id { readyID = ready ? id : nil }
                })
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
                    if abs(value.translation.width) > abs(value.translation.height) {
                        offset = value.translation.width
                    }
                }
                .onEnded { value in
                    let horizontal = abs(value.translation.width) > abs(value.translation.height)
                    if horizontal && value.translation.width > 90 { decide(asset, delete: false) }
                    else if horizontal && value.translation.width < -90 && canDelete { decide(asset, delete: true) }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { offset = 0 }
                })
        }.frame(maxHeight: .infinity)
    }

    private func decide(_ asset: PHAsset, delete: Bool) {
        if delete && readyID != asset.localIdentifier { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.easeInOut(duration: 0.2)) { model.decide(asset, delete: delete); offset = 0 }
    }

    private func controls(_ asset: PHAsset) -> some View {
        HStack(spacing: 30) {
            action("xmark", "Delete", color: .red) { decide(asset, delete: true) }
                .disabled(readyID != asset.localIdentifier || (protectFavorites && asset.isFavorite))
            action("arrow.uturn.backward", "Undo", color: .secondary) {
                withAnimation { model.undo() }
            }.disabled(model.decisions.isEmpty)
            action("checkmark", "Keep", color: .mint) { decide(asset, delete: false) }
        }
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
    private var reviewButton: some View {
        Button {
            showReview = true
        } label: {
            HStack {
                Image(systemName: "trash")
                Text("Review \(model.pending.count) items")
                Spacer()
                Image(systemName: "chevron.right")
            }.font(.headline).padding(16).frame(maxWidth: .infinity)
        }.buttonStyle(.borderedProminent).disabled(model.pending.isEmpty)
    }
    private var settings: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                }
                Section("Safety") {
                    Toggle("Protect favorites", isOn: $protectFavorites)
                    Button("Reset review progress", role: .destructive) { reset = true }
                }
                Section("Privacy") {
                    Text("No account, ads or analytics. Your media stays in your photo library. iCloud previews may download through Apple Photos.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showSettings = false } } }
            .confirmationDialog("Reset all review decisions?", isPresented: $reset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { model.clearProgress() }
            } message: { Text("This will not delete any photos or videos.") }
        }
    }
}

extension View {
    @ViewBuilder func cleanGlass() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
    }
}
