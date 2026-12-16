import SwiftUI
import Photos
import UIKit

private struct BurstGroup: Identifiable {
    let id: String
    let assets: [PHAsset]
}

struct ContentView: View {
    @ObservedObject var model: LibraryModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("protectFavorites") private var protectFavorites = true
    @State private var showReview = false
    @State private var showSettings = false
    @State private var replayGuide = false
    @AppStorage("SwipeClean.language") private var language = "system"
    @State private var reset = false
    

    @State private var tab = 0
    @State private var guide = false
    @State private var chooseMonth = false
    @State private var chooseAlbum = false
    @State private var albumTools = false
    @State private var burstPicker = false
    @State private var groupReview: MediaFilter?
    @State private var studio = false
    @State private var personal = false
    @State private var people = false
    @State private var life = false
    @State private var files = false
    @AppStorage("SwipeClean.onboarding.v3") private var onboarded = false
    @AppStorage("SwipeClean.swipeGuide.v3") private var swipeGuided = false
    @State private var swipeGuide = false
    @AppStorage("SwipeClean.autoplay") private var autoplay = false
    @AppStorage("SwipeClean.reverse") private var reverse = false
    @AppStorage("SwipeClean.sensitivity") private var sensitivity = 90.0

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { landing.navigationTitle("Dustlet") }
                .tabItem { Label("Home", systemImage: "house") }.tag(0)
            NavigationStack {
                Group { if model.authorized { home } else { photoPermission } }
                    .navigationTitle("Smart cleaning")
            }.tabItem { Label("Smart cleaning", systemImage: "sparkles") }.tag(4)
            NavigationStack {
                if model.authorized {
                        VStack(spacing: 10) {
                            dashboard
                            if let asset = model.remaining.first {
                                SwipeDeck(asset: asset, model: model).id(asset.localIdentifier)
                            } else if model.scanProgress != nil && model.filter.requiresScan {
                                Spacer()
                                ProgressView(value: model.scanProgress ?? 0)
                                scanStatus
                                Button("Cancel scan", role: .cancel) { model.cancelScan() }.disabled(model.scanCancelled)
                                Spacer()
                            } else if model.filter.requiresScan && !model.scanFinished {
                                Spacer()
                                ContentUnavailableView("Scan required", systemImage: "sparkles", description: Text("Start a new scan to refresh results."))
                                Button("Scan again") { model.startScan() }.buttonStyle(.borderedProminent)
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

                } else { photoPermission.navigationTitle("Swipe") }
            }.tabItem { Label("Swipe", systemImage: "rectangle.stack") }.tag(1)
            NavigationStack { statsList.navigationTitle("Statistics") }
                .tabItem { Label("Statistics", systemImage: "chart.bar.xaxis") }.tag(2)
            NavigationStack { settingsForm }
                .tabItem { Label("Settings", systemImage: "gearshape") }.tag(3)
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
        .sheet(isPresented: $people) { PeopleView() }
        .sheet(isPresented: $life) { LifeView() }
        .sheet(isPresented: $files) { FileStudioView() }
        .sheet(isPresented: $albumTools) { AlbumToolsView(model: model) }
        .sheet(isPresented: $studio) {
            NavigationStack {
                if model.authorized { MediaStudioView(model: model) }
                else { photoPermission.toolbar { Button("Done") { studio = false } } }
            }
        }
        .sheet(isPresented: $personal) {
            if model.authorized {
                PersonalIntelligenceView(model: model, intelligence: model.intelligence) { assets in
                    model.selectPersonal(assets); tab = 1; personal = false
                }
            } else {
                NavigationStack { photoPermission.toolbar { Button("Done") { personal = false } } }
            }
        }
        .sheet(item: $groupReview) { category in MediaGroupReview(model: model, category: category) }
        .sheet(isPresented: $burstPicker) {
            NavigationStack {
                List {
                    Button("All burst photos") { burstPicker = false; open(.bursts) }
                    ForEach(burstGroups) { group in
                        Button {
                            burstPicker = false; open(.bursts, burst: group.id)
                        } label: {
                            HStack {
                                if let first = group.assets.first {
                                    AssetPreview(asset: first, thumbnail: true).frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 12))
                                    VStack(alignment: .leading) {
                                        if let date = first.creationDate { Text(date, style: .date) }
                                        Text("\(group.assets.count) items").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }.navigationTitle("Burst photos").toolbar { Button("Done") { burstPicker = false } }
            }
        }
        .onChange(of: model.upcoming.map(\.localIdentifier), initial: true) { _, _ in CardImageCache.shared.preheat(model.upcoming) }
        .onAppear { model.protectFavorites = protectFavorites; if !onboarded { guide = true } }
        .onChange(of: protectFavorites) { _, value in model.protectFavorites = value }
        .onChange(of: tab) { _, value in if value == 1 && model.authorized && !swipeGuided { swipeGuide = true } }
        .onChange(of: model.authorized) { _, value in if value && tab == 1 && !swipeGuided { swipeGuide = true } }
        .onChange(of: model.filter) { _, value in if value.requiresScan && !model.scanFinished { model.startScan() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.reload(); CardImageCache.shared.preheat(model.upcoming) }
            if phase == .background { model.cancelScan(); model.flushProgress(); CardImageCache.shared.preheat([]) }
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

    private func open(_ filter: MediaFilter, month: String? = nil, album: String? = nil, burst: String? = nil) {
        model.select(filter, month: month, album: album, burst: burst)
        if filter.requiresScan && !model.scanFinished { model.startScan() }
        tab = 1
    }

    private var burstGroups: [BurstGroup] {
        Dictionary(grouping: model.assets.filter { $0.burstIdentifier != nil }, by: { $0.burstIdentifier ?? "" })
            .map { BurstGroup(id: $0.key, assets: $0.value) }
            .sorted { ($0.assets.first?.creationDate ?? .distantPast) > ($1.assets.first?.creationDate ?? .distantPast) }
    }

    private var landing: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 10) {
                    Image("DustletMark").resizable().scaledToFit().frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 13))
                    VStack(alignment: .leading) {
                        Text(verbatim: "dustlet.").font(.largeTitle.bold())
                        Text("A little less. A lot more.").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Estimated lifetime cleanup").font(.subheadline)
                    Text(MediaSizing.format(model.estimatedDeletedBytes)).font(.largeTitle.bold()).contentTransition(.numericText())
                    Text("Storage is reclaimed after Recently Deleted is emptied.").font(.caption)
                }.foregroundStyle(.white).padding(20).frame(maxWidth: .infinity, alignment: .leading)
                    .background(DustletBrand.indigo, in: RoundedRectangle(cornerRadius: 26))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    tile("Smart cleaning", icon: "sparkles", detail: Text("Photos")) { tab = 4 }
                    tile("Swipe", icon: "rectangle.stack", detail: Text("All media")) { open(.all) }
                    tile("Media Studio", icon: "wand.and.stars", detail: Text("Convert and compress")) { studio = true }
                    tile("Personal intelligence", icon: "brain", detail: Text("Your cleanup plan")) { personal = true }
                    tile("People", icon: "person.crop.circle", detail: Text("Contacts and groups")) { people = true }
                    tile("Life organizer", icon: "calendar", detail: Text("Calendar and reminders")) { life = true }
                    tile("File Studio", icon: "folder", detail: Text("Files and audio")) { files = true }
                    tile("Statistics", icon: "chart.bar.xaxis", detail: Text("Cleanup history")) { tab = 2 }
                    tile("Settings", icon: "gearshape", detail: Text("Appearance")) { tab = 3 }
                }
            }.padding(20)
        }.background(Color(uiColor: .systemGroupedBackground))
    }

    private var photoPermission: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 60)).foregroundStyle(DustletBrand.indigo)
            Text("Make space for what matters.").font(.title.bold()).multilineTextAlignment(.center)
            Text("Swipe left to mark, right to keep. Nothing is deleted until you confirm.").multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button {
                if model.authorization == .notDetermined { Task { await model.requestAccess() } }
                else if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                Text(model.authorization == .notDetermined ? "Allow photo access" : "Open Settings").frame(maxWidth: .infinity).padding(8)
            }.buttonStyle(.borderedProminent)
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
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
                    scanStatus
                    Button("Cancel scan", role: .cancel) { model.cancelScan() }.disabled(model.scanCancelled)
                } else if model.scanFinished {
                    Text("Analyzed \(model.scanResults.scanned) photos; \(model.scanResults.unavailable) unavailable").font(.caption).foregroundStyle(.secondary)
                    Text("Analyzed \(model.scanResults.videoScanned) videos; \(model.scanResults.videoUnavailable) unavailable").font(.caption).foregroundStyle(.secondary)
                    Text("Verified \(model.scanResults.verifiedResourceCount) resources; \(model.scanResults.verificationUnavailable) unavailable").font(.caption).foregroundStyle(.secondary)
                }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    category(.similar, "photo.stack")
                    category(.duplicates, "square.on.square")
                    category(.blurry, "camera.filters")
                    category(.dark, "moon")
                    category(.overexposed, "sun.max")
                    category(.bestShots, "star.circle")
                    category(.editedSimilar, "crop")
                    category(.accidental, "camera.metering.unknown")
                    category(.raw, "camera.aperture")
                    category(.livePhotos, "livephoto")
                    tile("Burst photos", icon: "square.stack", detail: Text("\(model.count(.bursts)) items")) { groupReview = .bursts }
                    tile("Swipe burst photos", icon: "rectangle.stack", detail: Text("All burst photos")) { burstPicker = true }
                    category(.closedEyes, "eye.slash")
                    category(.similarVideos, "film.stack")
                    category(.duplicateVideos, "rectangle.on.rectangle")
                    category(.verifiedPhotos, "checkmark.shield")
                    category(.verifiedVideos, "checkmark.shield.fill")
                    tile("Album tools", icon: "folder.badge.plus", detail: Text("Organize photos")) { albumTools = true }
                    category(.large, "externaldrive")
                    category(.screenshots, "iphone")
                    category(.recordings, "record.circle")
                    tile("Months", icon: "calendar", detail: Text(model.months.count.formatted())) { chooseMonth = true }
                    tile("Albums", icon: "folder", detail: Text(model.albums.count.formatted())) { chooseAlbum = true }
                }
                Text("Visual matches are suggestions. Verified duplicates use matching original file bytes. Cloud-only or edited media may be skipped.").font(.caption).foregroundStyle(.secondary)
                Button { open(.all) } label: { Label("Review entire library", systemImage: "rectangle.stack").frame(maxWidth: .infinity).padding(10) }
                    .buttonStyle(.borderedProminent)
                reviewButton
            }.padding(16)
        }
    }
    private var scanStatus: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.scanCancelled { Text("Cancelling scan…") }
            else {
                switch model.scanStage {
                case .photos: Text("Analyzing photos…")
                case .videos: Text("Analyzing videos…")
                case .verifying: Text("Verifying original files…")
                }
            }
            if let progress = model.scanProgress { Text(progress.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit() }
        }.font(.caption).foregroundStyle(.secondary)
    }
    private func category(_ filter: MediaFilter, _ icon: String) -> some View {
        let smart = filter.requiresScan
        return tile(filter.title, icon: icon, detail: smart && !model.scanFinished ? Text("Tap to scan") : Text("\(model.count(filter)) items")) {
            if [.similar, .verifiedPhotos, .verifiedVideos].contains(filter) {
                if !model.scanFinished { model.startScan() }; groupReview = filter
            } else { open(filter) }
        }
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
                        ForEach(MediaFilter.allCases.filter { $0 != .personal || model.filter == .personal }) { Text($0.title).tag($0) }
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
            if let asset = model.remaining.first, model.scanResults.bestShots.contains(asset.localIdentifier) {
                Label("Recommended shot — review before deleting", systemImage: "star.fill")
                    .font(.caption).foregroundStyle(DustletBrand.indigo)
            }
            if model.refreshedReviewCount > 0 {
                HStack {
                    Text("Changed media returned to review").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("OK") { model.acknowledgeRefreshedReview() }.font(.caption)
                }
            }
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
                    LabeledContent { Text(MediaSizing.format(model.estimatedPendingBytes)) } label: { Text(model.hasEstimatedPendingBytes ? "Estimated pending size" : "Verified pending size") }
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
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.5.5")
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
