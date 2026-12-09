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
    @State private var showStats = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if model.authorized {
                    dashboard
                    if let asset = model.remaining.first {
                        SwipeDeck(asset: asset, model: model)
                            .id(asset.localIdentifier)
                    } else {
                        Spacer()
                        ContentUnavailableView("All caught up!", systemImage: "checkmark.seal", description: Text("Choose another filter or review your deletion list."))
                        Button("Undo") { model.undo() }.disabled(model.decisions.isEmpty)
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
                    Button { showStats = true } label: {
                        Image(systemName: "chart.bar.xaxis").foregroundStyle(.mint)
                    }.accessibilityLabel("Statistics").disabled(!model.authorized)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showReview) { ReviewView(model: model) }
            .sheet(isPresented: $showSettings) { settings }
            .sheet(isPresented: $showStats) { statistics }
            .onChange(of: model.upcoming.map(\.localIdentifier), initial: true) { _, _ in
                CardImageCache.shared.preheat(model.upcoming)
            }
            .onAppear { model.protectFavorites = protectFavorites }
            .onChange(of: protectFavorites) { _, value in model.protectFavorites = value }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { model.reload() }
                if phase == .background { model.flushProgress() }
            }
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
                    Picker("Sort order", selection: $model.order) {
                        ForEach(MediaOrder.allCases) { Text($0.title).tag($0) }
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
                Text(model.order.title)
                if let month = model.month { Text(model.monthLabel(month)) }
            }.font(.caption).foregroundStyle(.secondary)
            if model.authorization == .limited {
                Text("Limited access — manage photo permissions in Settings.").font(.caption2).foregroundStyle(.secondary)
            }
        }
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
    private var statistics: some View {
        NavigationStack {
            List {
                Section("Library overview") {
                    LabeledContent("Total media", value: model.assets.count.formatted())
                    LabeledContent("Reviewed", value: (model.decisions.filter { decision in !decision.delete }.count + model.pending.count).formatted())
                    LabeledContent("Marked for deletion", value: model.pending.count.formatted())
                }
                Section("Current filter") {
                    ProgressView(value: Double(model.reviewedCount), total: Double(max(1, model.filtered.count)))
                    LabeledContent("Reviewed", value: model.reviewedCount.formatted())
                    LabeledContent("Remaining", value: model.remaining.count.formatted())
                    Text(model.order.title)
                }
            }
            .navigationTitle("Statistics")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showStats = false } } }
        }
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
                Section("Developer") {
                    LabeledContent("Developer", value: "Talha Ateş")
                    Link(destination: URL(string: "https://github.com/2xytalha")!) {
                        Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Link(destination: URL(string: "https://talhaates.qd.je")!) {
                        Label("Website", systemImage: "globe")
                    }
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.2.0")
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
