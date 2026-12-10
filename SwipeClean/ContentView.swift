import SwiftUI
import Photos
import UIKit

struct ContentView: View {
    @ObservedObject var model: LibraryModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("protectFavorites") private var protectFavorites = true
    @State private var showReview = false
    @State private var showSettings = false
    @State private var replayGuide = false
    @AppStorage("SwipeClean.language") private var language = "system"
    @AppStorage("SwipeClean.icon") private var iconTheme = "Pearl"
    @State private var iconError: String?
    @State private var reset = false
    

    @State private var tab = 0
    @State private var guide = false
    @State private var chooseMonth = false
    @State private var chooseAlbum = false
    @AppStorage("SwipeClean.onboarding.v3") private var onboarded = false
    @AppStorage("SwipeClean.swipeGuide.v3") private var swipeGuided = false
    @State private var swipeGuide = false
    @AppStorage("SwipeClean.autoplay") private var autoplay = false
    @AppStorage("SwipeClean.reverse") private var reverse = false
    @AppStorage("SwipeClean.sensitivity") private var sensitivity = 90.0

    var body: some View {
        Group {
            if model.authorized {
                TabView(selection: $tab) {
                    NavigationStack { home.navigationTitle("SwipeClean") }
                        .tabItem { Label("Home", systemImage: "house") }.tag(0)
                    NavigationStack {
                        VStack(spacing: 10) {
                            dashboard
                            if let asset = model.remaining.first {
                                SwipeDeck(asset: asset, model: model).id(asset.localIdentifier)
                            } else if model.scanProgress != nil && [.similar,.duplicates,.blurry].contains(model.filter) {
                                Spacer()
                                ProgressView(value: model.scanProgress ?? 0)
                                Text("Scanning local photos…").foregroundStyle(.secondary)
                                Spacer()
                            } else {
                                Spacer()
                                ContentUnavailableView("All caught up!", systemImage: "checkmark.seal", description: Text("Choose another filter or review your deletion list."))
                                Button("Undo") { model.undo() }.disabled(model.decisions.isEmpty)
                                Spacer()
                            }
                            reviewButton
                        }.padding(.horizontal, 16).padding(.vertical, 8)
                            .toolbar(.hidden, for: .navigationBar)
                    }.tabItem { Label("Swipe", systemImage: "rectangle.stack") }.tag(1)
                    NavigationStack { statsList.navigationTitle("Statistics") }
                        .tabItem { Label("Statistics", systemImage: "chart.bar.xaxis") }.tag(2)
                    NavigationStack { settingsForm }.tabItem { Label("Settings", systemImage: "gearshape") }.tag(3)
                }
            } else {
                NavigationStack {
                    VStack(spacing: 18) {
                        Spacer()
                        Image(systemName: "photo.on.rectangle.angled").font(.system(size: 64)).foregroundStyle(Color.accentColor)
                        Text("Make space for what matters.").font(.largeTitle.bold()).multilineTextAlignment(.center)
                        Text("Swipe left to mark, right to keep. Nothing is deleted until you confirm.").multilineTextAlignment(.center).foregroundStyle(.secondary)
                        Button {
                            if model.authorization == .notDetermined { Task { await model.requestAccess() } }
                            else if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        } label: { Text(model.authorization == .notDetermined ? "Allow photo access" : "Open Settings").frame(maxWidth: .infinity).padding(8) }
                        .buttonStyle(.borderedProminent)
                        Spacer()
                    }.padding(24).navigationTitle("SwipeClean").toolbar { settingsToolbar }
                }
            }
        }
        .sheet(isPresented: $showReview) { ReviewView(model: model) }
        .sheet(isPresented: $showSettings) { NavigationStack { settingsForm.toolbar { Button("Done") { showSettings = false } } } }
        .fullScreenCover(isPresented: $replayGuide) { GuideView(swipeOnly: false, completeGuide: true) { replayGuide = false; onboarded = true; swipeGuided = true } }
        .fullScreenCover(isPresented: $guide) { GuideView(swipeOnly: false) { onboarded = true; guide = false } }
        .fullScreenCover(isPresented: $swipeGuide) { GuideView(swipeOnly: true) { swipeGuided = true; swipeGuide = false } }
        .sheet(isPresented: $chooseMonth) {
            NavigationStack { List(model.months, id: \.self) { month in
                Button(model.monthLabel(month, locale: AppLanguage.locale(language))) { chooseMonth = false; open(.all, month: month) }
            }.navigationTitle("Month").toolbar { Button("Done") { chooseMonth = false } } }
        }
        .sheet(isPresented: $chooseAlbum) {
            NavigationStack { List(model.albums) { album in
                Button(album.title) { chooseAlbum = false; open(.all, album: album.id) }
            }.navigationTitle("Albums").toolbar { Button("Done") { chooseAlbum = false } } }
        }
        .onChange(of: model.upcoming.map(\.localIdentifier), initial: true) { _, _ in CardImageCache.shared.preheat(model.upcoming) }
        .onAppear { model.protectFavorites = protectFavorites; if !onboarded { guide = true } }
        .onChange(of: protectFavorites) { _, value in model.protectFavorites = value }
        .onChange(of: tab) { _, value in if value == 1 && !swipeGuided { swipeGuide = true } }
        .onChange(of: model.filter) { _, value in if [.similar,.duplicates,.blurry].contains(value) && !model.scanFinished { model.startScan() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.reload() }
            if phase == .background { model.flushProgress() }
        }
        .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: { Text(model.error ?? "") }
        .alert("Deletion complete", isPresented: Binding(get: { model.deletedCount != nil }, set: { if !$0 { model.deletedCount = nil } })) {
            Button("OK") { model.deletedCount = nil }
        } message: { Text("Items moved to Recently Deleted. Empty that album in Photos to reclaim storage immediately.") }
    }

    @ToolbarContentBuilder private var settingsToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button { showSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings")
        }
    }

    private func open(_ filter: MediaFilter, month: String? = nil, album: String? = nil) {
        model.select(filter, month: month, album: album)
        if [.similar, .duplicates, .blurry].contains(filter) && !model.scanFinished { model.startScan() }
        tab = 1
    }

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Library overview").font(.subheadline).foregroundStyle(.secondary)
                    Text(MediaSizing.format(model.estimatedDeletedBytes)).font(.largeTitle.bold()).foregroundStyle(Color.accentColor)
                    Text("Estimated lifetime cleanup").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Text("Storage is reclaimed after Recently Deleted is emptied.").font(.caption2).foregroundStyle(.secondary)
                    ProgressView(value: Double(model.totalReviewed), total: Double(max(1, model.assets.count)))
                    Text("\(model.assets.count) media items").font(.caption).foregroundStyle(.secondary)
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 26))
                HStack {
                    Text("Smart cleaning").font(.title2.bold())
                    Spacer()
                    Button { model.startScan() } label: { Image(systemName: "arrow.clockwise") }.disabled(model.scanProgress != nil)
                        .accessibilityLabel("Scan again")
                }
                if let progress = model.scanProgress {
                    ProgressView(value: progress)
                    Text("Scanning local photos…").font(.caption).foregroundStyle(.secondary)
                } else if model.scanFinished {
                    Text("Analyzed \(model.scanResults.scanned) photos; \(model.scanResults.unavailable) unavailable").font(.caption).foregroundStyle(.secondary)
                }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    category(.similar, "photo.stack")
                    category(.duplicates, "square.on.square")
                    category(.blurry, "camera.filters")
                    category(.large, "externaldrive")
                    category(.screenshots, "iphone")
                    category(.recordings, "record.circle")
                    tile("Months", icon: "calendar", detail: Text(model.months.count.formatted())) { chooseMonth = true }
                    tile("Albums", icon: "folder", detail: Text(model.albums.count.formatted())) { chooseAlbum = true }
                }
                Text("Smart results are suggestions. Cloud-only photos may be skipped; sizes are estimates.").font(.caption).foregroundStyle(.secondary)
                Button { open(.all) } label: { Label("Review entire library", systemImage: "rectangle.stack").frame(maxWidth: .infinity).padding(10) }
                    .buttonStyle(.borderedProminent)
                reviewButton
            }.padding(16)
        }
    }
    private func category(_ filter: MediaFilter, _ icon: String) -> some View {
        let smart = [MediaFilter.similar, .duplicates, .blurry].contains(filter)
        return tile(filter.title, icon: icon, detail: smart && !model.scanFinished ? Text("Tap to scan") : Text("\(model.count(filter)) items")) { open(filter) }
    }
    private func tile(_ title: LocalizedStringKey, icon: String, detail: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.title2).foregroundStyle(Color.accentColor)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                detail.font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, minHeight: 88, alignment: .leading).padding(14)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
        }.buttonStyle(.plain)
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(model.remaining.count) left").font(.title2.bold()).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.7)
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
                            Text(model.monthLabel(month, locale: AppLanguage.locale(language))).tag(Optional(month))
                        }
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3").font(.headline).frame(width: 44, height: 44).cleanGlass().accessibilityLabel("Filter")
                }
            }
            ProgressView(value: Double(model.reviewedCount), total: Double(max(1, model.filtered.count)))
            HStack(spacing: 6) {
                Text("\(model.reviewedCount) / \(model.filtered.count)")
                Spacer()
                Text(model.filter.title)
                if model.albumID != nil { Text("Albums") }
                Text(model.order.title)
                if let month = model.month { Text(model.monthLabel(month, locale: AppLanguage.locale(language))) }
            }.font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.65)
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
            }.font(.subheadline.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 7).frame(maxWidth: .infinity)
        }.buttonStyle(.borderedProminent).disabled(model.pending.isEmpty)
    }
    private var statsList: some View {
        List {
                Section("Library overview") {
                    LabeledContent("Total media", value: model.assets.count.formatted())
                    LabeledContent("Reviewed", value: model.totalReviewed.formatted())
                    LabeledContent("Kept", value: model.keptCount.formatted())
                    LabeledContent("Deleted", value: model.totalDeleted.formatted())
                    LabeledContent("Estimated deleted size", value: MediaSizing.format(model.estimatedDeletedBytes))
                    LabeledContent("Estimated pending size", value: MediaSizing.format(model.estimatedPendingBytes))
                    LabeledContent("Marked for deletion", value: model.pending.count.formatted())
                }
                Section("Current filter") {
                    ProgressView(value: Double(model.reviewedCount), total: Double(max(1, model.filtered.count)))
                    LabeledContent("Reviewed", value: model.reviewedCount.formatted())
                    LabeledContent("Remaining", value: model.remaining.count.formatted())
                    Text(model.order.title)
                }
                Section("Cleanup history") {
                    if model.deletionHistory.isEmpty { Text("No cleanup history yet").foregroundStyle(.secondary) }
                    ForEach(model.deletionHistory.reversed()) { record in
                        LabeledContent { Text(MediaSizing.format(record.estimatedBytes)) } label: {
                            VStack(alignment: .leading) { Text("\(record.count) items"); Text(record.date, style: .date).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
    }

    private var settingsForm: some View {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                }
                Section("Language") {
                    Picker("Language", selection: $language) {
                        ForEach(AppLanguage.options, id: \.code) { item in Text(verbatim: item.name).tag(item.code) }
                    }
                }
                Section("App icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 9), count: 4), spacing: 15) {
                        ForEach(IconTheme.allCases) { theme in
                            Button { changeIcon(theme) } label: {
                                VStack(spacing: 6) {
                                    Image("Preview" + theme.rawValue)
                                        .resizable().scaledToFit()
                                        .frame(maxWidth: .infinity)
                                        .aspectRatio(1, contentMode: .fit)
                                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                                .strokeBorder(iconTheme == theme.rawValue ? theme.accent : Color.primary.opacity(0.08), lineWidth: iconTheme == theme.rawValue ? 3 : 1)
                                        }
                                        .overlay(alignment: .topTrailing) {
                                            if iconTheme == theme.rawValue {
                                                Image(systemName: "checkmark.circle.fill").font(.system(size: 17, weight: .semibold))
                                                    .foregroundStyle(.white, theme.accent)
                                                    .padding(4)
                                            }
                                        }
                                    Text(theme.title).font(.caption2.weight(.medium)).foregroundStyle(.primary)
                                        .lineLimit(1).minimumScaleFactor(0.65)
                                }.frame(maxWidth: .infinity)
                            }.buttonStyle(.plain)
                                .accessibilityAddTraits(iconTheme == theme.rawValue ? .isSelected : [])
                        }
                    }.padding(.vertical, 8)
                }
                Section("Swipe controls") {
                    Toggle("Autoplay videos", isOn: $autoplay)
                    Toggle("Reverse horizontal gestures", isOn: $reverse)
                    Text("Swipe distance").font(.caption)
                    Slider(value: $sensitivity, in: 60...140, step: 10)
                    Button("Usage guide") { if showSettings { showSettings = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { replayGuide = true } } else { replayGuide = true } }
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
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.4.1")
                }
                Section("Privacy") {
                    Text("No account, ads or analytics. Your media stays in your photo library. iCloud previews may download through Apple Photos.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .confirmationDialog("Reset all review decisions?", isPresented: $reset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { model.clearProgress() }
            } message: { Text("This will not delete any photos or videos.") }
            .alert("Operation failed", isPresented: Binding(get: { iconError != nil }, set: { if !$0 { iconError = nil } })) { Button("OK") { iconError = nil } } message: { Text(iconError ?? "") }
    }
    private func changeIcon(_ theme: IconTheme) {
        guard iconTheme != theme.rawValue else { return }
        guard UIApplication.shared.supportsAlternateIcons else { iconError = AppLanguage.localized("Icon switching unavailable"); return }
        UIApplication.shared.setAlternateIconName(theme == .Pearl ? nil : "AppIcon" + theme.rawValue) { error in
            DispatchQueue.main.async { if let error { iconError = error.localizedDescription } else { iconTheme = theme.rawValue } }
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
