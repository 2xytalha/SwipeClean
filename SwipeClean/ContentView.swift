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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var swipeMode = false
    @AppStorage("Dustlet.autoLoadCloudPreviews") private var autoLoadCloudPreviews = true
    @State private var showFilters = false
    @State private var filterSelection: MediaFilter?
    @State private var showScanChoice = false
    @State private var scanChoiceTarget: MediaFilter?
    @State private var scanChoiceGroup = false
    @State private var scanChoiceMonth: String?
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
    @AppStorage("Dustlet.onboarding.v4") private var onboarded = false
    @AppStorage("SwipeClean.swipeGuide.v3") private var swipeGuided = false
    @State private var swipeGuide = false
    @AppStorage("SwipeClean.autoplay") private var autoplay = false
    @AppStorage("SwipeClean.reverse") private var reverse = false
    @AppStorage("SwipeClean.sensitivity") private var sensitivity = 90.0

    var body: some View {
        lifecycleView
        .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: { Text(model.error ?? "") }
        .alert("Deletion complete", isPresented: Binding(get: { model.deletedCount != nil }, set: { if !$0 { model.deletedCount = nil } })) {
            Button("OK") { model.deletedCount = nil }
        } message: { Text("Items moved to Recently Deleted. Empty that album in Photos to reclaim storage immediately.") }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            NavigationStack { landing.toolbar(.hidden, for: .navigationBar) }
                .tabItem { Label("Home", systemImage: "house") }.tag(0)
            NavigationStack {
                Group {
                    if !model.authorized { photoPermission }
                    else if swipeMode { swipeWorkspace }
                    else { home }
                }
                .navigationTitle(Text(swipeMode ? "Swipe" : "Clean"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if model.authorized && swipeMode {
                            Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { swipeMode = false } } label: {
                                Label("Categories", systemImage: "chevron.backward")
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        if model.authorized && !swipeMode { Button { open(.all) } label: { Image(systemName: "rectangle.stack") }.accessibilityLabel("Swipe") }
                    }
                }
            }.tabItem { Label("Clean", systemImage: "sparkles") }.tag(1)
            NavigationStack { toolsHub.navigationTitle("Tools") }
                .tabItem { Label("Tools", systemImage: "square.grid.2x2") }.tag(4)
            NavigationStack { statsList.navigationTitle("Activity") }
                .tabItem { Label("Activity", systemImage: "chart.bar.xaxis") }.tag(2)
            NavigationStack { settingsForm }
                .tabItem { Label("Settings", systemImage: "gearshape") }.tag(3)
        }
    }

    private var reviewPresentations: some View {
        tabs
        .sheet(isPresented: $showFilters, onDismiss: {
            if let selection = filterSelection {
                filterSelection = nil
                chooseFilter(selection, group: false, month: model.month)
            }
        }) {
            MediaFilterSheet(model: model, selected: { value in filterSelection = value; showFilters = false })
        }
        .alert("Keep reviewing while scanning?", isPresented: $showScanChoice) {
            Button("Swipe all media") { open(.all) }
            Button(LocalizedStringKey(scanChoiceTarget == nil ? "Watch scan" : "Wait for this category")) { continueScanChoice() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("One scan analyzes all categories. You can keep swiping while it runs; changing categories will not restart it.")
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
    }

    private var modulePresentations: some View {
        reviewPresentations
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
        .sheet(isPresented: $personal, onDismiss: {
            if tab == 1 && swipeMode && model.authorized && !swipeGuided { swipeGuide = true }
        }) {
            if model.authorized {
                PersonalIntelligenceView(model: model, intelligence: model.intelligence) { assets in
                    model.selectPersonal(assets); swipeMode = true; tab = 1; personal = false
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
    }

    private var bufferedView: some View {
        modulePresentations
        .onChange(of: model.upcoming.map { CardImageCache.revisionKey($0) }, initial: true) { _, _ in syncCardBuffer() }
        .onChange(of: autoLoadCloudPreviews) { _, _ in syncCardBuffer() }
        .onChange(of: tab) { _, _ in syncCardBuffer() }
        .onChange(of: swipeMode) { _, _ in syncCardBuffer() }
        .onChange(of: model.authorized) { _, _ in syncCardBuffer() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            CardImageCache.shared.trimForMemoryPressure()
        }
    }

    private var lifecycleView: some View {
        bufferedView
        .onAppear { model.protectFavorites = protectFavorites; if !onboarded { guide = true } }
        .onChange(of: protectFavorites) { _, value in model.protectFavorites = value }
        .onChange(of: tab) { _, value in if value == 1 && swipeMode && model.authorized && !swipeGuided && !personal { swipeGuide = true } }
        .onChange(of: model.authorized) { _, value in if value && tab == 1 && swipeMode && !swipeGuided && !personal && !studio { swipeGuide = true } }
        .onChange(of: swipeMode) { _, value in if value && tab == 1 && model.authorized && !swipeGuided && !personal { swipeGuide = true } }
        .onChange(of: model.authorized) { _, value in
            if value && tab == 1 && !swipeMode { requestAnalysis() }
        }
        .onChange(of: tab) { _, value in
            if value == 1 && !swipeMode && model.authorized && !model.scanFinished && model.scanProgress == nil && !model.scanCancelled { requestAnalysis() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.reload(); syncCardBuffer() }
            if phase != .active { CardImageCache.shared.preheat([], allowNetwork: false) }
            if phase == .background { model.flushProgress() }
        }

    }

    @ToolbarContentBuilder private var settingsToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button { showSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings")
        }
    }

    private func syncCardBuffer() {
        let active = scenePhase == .active && tab == 1 && swipeMode && model.authorized
        CardImageCache.shared.preheat(active ? model.upcoming : [], allowNetwork: autoLoadCloudPreviews)
    }
    private func open(_ filter: MediaFilter, month: String? = nil, album: String? = nil, burst: String? = nil) {
        model.select(filter, month: month, album: album, burst: burst)
        model.ensureScan()
        swipeMode = true; tab = 1
    }

    private var burstGroups: [BurstGroup] {
        Dictionary(grouping: model.assets.filter { $0.burstIdentifier != nil }, by: { $0.burstIdentifier ?? "" })
            .map { BurstGroup(id: $0.key, assets: $0.value) }
            .sorted { ($0.assets.first?.creationDate ?? .distantPast) > ($1.assets.first?.creationDate ?? .distantPast) }
    }

    private var columns: [GridItem] {
        dynamicType.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible()), GridItem(.flexible())]
    }
    private func openClean() {
        swipeMode = false; tab = 1
        if model.authorized && !model.scanFinished && model.scanProgress == nil && !model.scanCancelled { requestAnalysis() }
    }
    private func requestAnalysis(target: MediaFilter? = nil, group: Bool = false, force: Bool = false, month: String? = nil, depth: ScanDepth = .quick) {
        guard model.authorized else { return }
        if force || (!model.scanFinished && model.scanProgress == nil) || (target?.requiresDetailedScan == true && model.completedDepth != .detailed && model.scanProgress == nil) {
            model.startScan(depth: target?.requiresDetailedScan == true ? .detailed : depth)
        }
        if model.scanProgress != nil {
            scanChoiceTarget = target; scanChoiceGroup = group; scanChoiceMonth = month; showScanChoice = true
        } else if let target {
            if group { groupReview = target } else { open(target, month: month) }
        }
    }
    private func continueScanChoice() {
        if let target = scanChoiceTarget {
            if scanChoiceGroup { groupReview = target } else { open(target, month: scanChoiceMonth) }
        } else { swipeMode = false; tab = 1 }
    }
    private func chooseFilter(_ filter: MediaFilter, group: Bool, month: String? = nil) {
        if filter == .personal { return }
        if !model.resultsReady(filter) { requestAnalysis(target: filter, group: group, month: month) }
        else if group { groupReview = filter }
        else { open(filter, month: month) }
    }
    private var landing: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    Image("DustletMark").resizable().scaledToFit().frame(width: 54, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 15)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        (Text(verbatim: "dustlet") + Text(verbatim: ".").foregroundColor(DustletBrand.indigo)).font(.largeTitle.bold()).accessibilityLabel("Dustlet")
                        Text("A little less. A lot more.").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Label("Estimated lifetime cleanup", systemImage: "sparkles").font(.subheadline.weight(.medium))
                    Text(MediaSizing.format(model.estimatedDeletedBytes)).font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .contentTransition(.numericText()).minimumScaleFactor(0.6)
                    Text("Storage is reclaimed after Recently Deleted is emptied.").font(.caption).foregroundStyle(.white.opacity(0.90))
                    Button { openClean() } label: {
                        Label("Start cleaning", systemImage: "arrow.right.circle.fill").font(.headline)
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                    }.buttonStyle(.plain).foregroundStyle(DustletBrand.indigo).background(.white, in: RoundedRectangle(cornerRadius: 15))
                }.foregroundStyle(.white).padding(22).frame(maxWidth: .infinity, alignment: .leading)
                    .background(DustletHeroBackground()).clipShape(RoundedRectangle(cornerRadius: 28))
                if model.authorized && !model.pending.isEmpty {
                    Button { showReview = true } label: {
                        HStack(spacing: 12) {
                            DustletGlyph(symbol: "tray.full")
                            VStack(alignment: .leading) {
                                Text("Review \(model.pending.count) items").font(.headline)
                                Text(MediaSizing.format(model.estimatedPendingBytes)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.forward").foregroundStyle(.secondary)
                        }.padding(16).dustletSurface()
                    }.buttonStyle(DustletPressStyle())
                }
                Text("Your spaces").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, spacing: 12) {
                    tile("Photos and videos", icon: "photo.on.rectangle.angled", detail: Text("Smart cleaning")) { openClean() }
                    tile("People", icon: "person.crop.circle", detail: Text("Contacts and groups")) { people = true }
                    tile("Life organizer", icon: "calendar", detail: Text("Calendar and reminders")) { life = true }
                    tile("File Studio", icon: "folder", detail: Text("Files and audio")) { files = true }
                }
                Text("Quick tools").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, spacing: 12) {
                    tile("Swipe", icon: "rectangle.stack", detail: Text("All media")) { open(.all) }
                    tile("Media Studio", icon: "wand.and.stars", detail: Text("Convert and compress")) { studio = true }
                    tile("Personal intelligence", icon: "brain", detail: Text("Your cleanup plan")) { personal = true }
                    tile("Activity", icon: "chart.bar.xaxis", detail: Text("Cleanup history")) { tab = 2 }
                }
                Label("Private by design", systemImage: "lock.shield").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }.padding(20)
        }.dustletBackground()
    }
    private var toolsHub: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                DustletModuleHeader(symbol: "wand.and.stars", title: "Tools", subtitle: "Make your media and everyday spaces work for you.")
                Text("Media tools").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, spacing: 12) {
                    tile("Media Studio", icon: "wand.and.stars", detail: Text("Convert and compress")) { studio = true }
                    tile("Personal intelligence", icon: "brain", detail: Text("Your cleanup plan")) { personal = true }
                    tile("Album tools", icon: "folder.badge.plus", detail: Text("Organize photos")) {
                        if model.authorized { albumTools = true } else { openClean() }
                    }
                    tile("Swipe", icon: "rectangle.stack", detail: Text("All media")) { open(.all) }
                }
                Text("Everyday organization").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, spacing: 12) {
                    tile("People", icon: "person.crop.circle", detail: Text("Contacts and groups")) { people = true }
                    tile("Life organizer", icon: "calendar", detail: Text("Calendar and reminders")) { life = true }
                    tile("File Studio", icon: "folder", detail: Text("Files and audio")) { files = true }
                }
            }.padding(18)
        }.dustletBackground()
    }
    private var swipeWorkspace: some View {
        VStack(spacing: 10) {
                            dashboard
                            if let asset = model.remaining.first {
                                SwipeDeck(asset: asset, model: model).id(asset.localIdentifier)
                                    .transition(.identity)
                            } else if model.scanProgress != nil && !model.resultsReady(model.filter) {
                                Spacer()
                                ProgressView(value: model.scanProgress ?? 0)
                                scanStatus
                                Button("Swipe all media") { open(.all) }.buttonStyle(.borderedProminent)
                                Button("Cancel scan", role: .cancel) { model.cancelScan() }.disabled(model.scanCancelled)
                                Spacer()
                            } else if !model.resultsReady(model.filter) {
                                Spacer()
                                ContentUnavailableView("Scan required", systemImage: "sparkles", description: Text("Start a new scan to refresh results."))
                                Button(model.filter.requiresDetailedScan ? LocalizedStringKey("Run detailed scan") : LocalizedStringKey("Scan again")) { requestAnalysis(target: model.filter, force: true, month: model.month) }.buttonStyle(.borderedProminent)
                                Spacer()
                            } else {
                                Spacer()
                                ContentUnavailableView("All caught up!", systemImage: "checkmark.seal", description: Text("Choose another filter or review your deletion list."))
                                Button("Undo") { model.undo() }.disabled(model.decisions.isEmpty)
                                Spacer()
                            }
                            reviewButton
                        }.padding(.horizontal, 16).padding(.vertical, 8).dustletBackground()
    }

    private var photoPermission: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 60)).foregroundStyle(DustletBrand.indigo)
            Text("Make space for what matters.").font(.title.bold()).multilineTextAlignment(.center)
            Text(LocalizedStringKey(reverse ? "Swipe right to mark, left to keep. Nothing is deleted until you confirm." : "Swipe left to mark, right to keep. Nothing is deleted until you confirm.")).multilineTextAlignment(.center).foregroundStyle(.secondary)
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
                DustletModuleHeader(symbol: "sparkles", title: "Smart cleaning", subtitle: "Explore suggestions and review your media before removing anything.")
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
                    Menu {
                        Button { requestAnalysis(force: true, depth: .quick) } label: { Label("Quick scan", systemImage: "bolt.fill") }
                        Button { requestAnalysis(force: true, depth: .detailed) } label: { Label("Detailed scan", systemImage: "sparkles") }
                    } label: { Image(systemName: "arrow.clockwise") }.disabled(model.scanProgress != nil)
                        .accessibilityLabel("Scan again")
                }
                if let progress = model.scanProgress {
                    Text(LocalizedStringKey(model.activeDepth == .quick ? "Quick scan" : "Detailed scan")).font(.headline)
                    ProgressView(value: progress)
                    scanStatus
                    HStack {
                        Button("Swipe all media") { open(.all) }.buttonStyle(.borderedProminent)
                        Button("Cancel scan", role: .cancel) { model.cancelScan() }.disabled(model.scanCancelled)
                    }
                } else if model.scanFinished {
                    Label(LocalizedStringKey(model.completedDepth == .detailed ? "Detailed scan complete" : "Quick scan complete"), systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(DustletBrand.indigo)
                    if model.completedDepth != .detailed {
                        Text("Quick scan checks small local previews and likely copies. Detailed scan is needed for face and edited-copy analysis.").font(.caption).foregroundStyle(.secondary)
                        Button("Run detailed scan") { requestAnalysis(force: true, depth: .detailed) }.buttonStyle(.bordered)
                    }
                    Text("Analyzed \(model.scanResults.scanned) photos; \(model.scanResults.unavailable) unavailable").font(.caption).foregroundStyle(.secondary)
                    Text("Analyzed \(model.scanResults.videoScanned) videos; \(model.scanResults.videoUnavailable) unavailable").font(.caption).foregroundStyle(.secondary)
                    if model.scanResults.videoNotSampled > 0 { Text("\(model.scanResults.videoNotSampled) videos skipped by candidate filtering").font(.caption).foregroundStyle(.secondary) }
                    Text("Verified \(model.scanResults.verifiedResourceCount) resources; \(model.scanResults.verificationUnavailable) unavailable").font(.caption).foregroundStyle(.secondary)
                    if let date = model.lastScanDate { Text(date, format: .dateTime.day().month().hour().minute()).font(.caption).foregroundStyle(.secondary) }
                    if model.scanNeedsRefresh { Label("Library changed. Unaffected results are kept; scan again to update.", systemImage: "arrow.clockwise.circle").font(.caption).foregroundStyle(.secondary) }
                } else {
                    Button { requestAnalysis(force: true, depth: .quick) } label: { Label("Quick scan", systemImage: "bolt.fill").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                    Button("Detailed scan") { requestAnalysis(force: true, depth: .detailed) }.buttonStyle(.bordered)
                }
                LazyVGrid(columns: columns, spacing: 12) {
                    category(.similar, "photo.stack")
                    category(.duplicates, "square.on.square")
                    category(.blurry, "camera.filters")
                    category(.dark, "moon")
                    category(.overexposed, "sun.max")
                    category(.bestShots, "star.circle")
                    category(.editedSimilar, "crop")
                    category(.accidental, "camera.metering.unknown")
                }
                Text("Photo organization").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, spacing: 12) {
                    category(.raw, "camera.aperture")
                    category(.livePhotos, "livephoto")
                    tile("Burst photos", icon: "square.stack", detail: Text("\(model.count(.bursts)) items")) { groupReview = .bursts }
                    tile("Swipe burst photos", icon: "rectangle.stack", detail: Text("All burst photos")) { burstPicker = true }
                    category(.closedEyes, "eye.slash")
                }
                Text("Videos and verified copies").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, spacing: 12) {
                    category(.similarVideos, "film.stack")
                    category(.duplicateVideos, "rectangle.on.rectangle")
                    category(.verifiedPhotos, "checkmark.shield")
                    category(.verifiedVideos, "checkmark.shield.fill")
                }
                Text("Library filters").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, spacing: 12) {
                    tile("Album tools", icon: "folder.badge.plus", detail: Text("Organize photos")) { albumTools = true }
                    category(.large, "externaldrive")
                    category(.screenshots, "iphone")
                    category(.recordings, "record.circle")
                    tile("Months", icon: "calendar", detail: Text(model.months.count.formatted())) { chooseMonth = true }
                    tile("Albums", icon: "folder", detail: Text(model.albums.count.formatted())) { chooseAlbum = true }
                }
                Text("Visual matches are suggestions. Verified duplicates use matching original file bytes. Cloud-only or edited media may be skipped.").font(.caption).foregroundStyle(.secondary)
                Label("Scans never download from iCloud.", systemImage: "icloud.slash").font(.caption).foregroundStyle(.secondary)
                Button { open(.all) } label: { Label("Review entire library", systemImage: "rectangle.stack").frame(maxWidth: .infinity).padding(10) }
                    .buttonStyle(.borderedProminent)
                reviewButton
            }.padding(16)
        }.dustletBackground()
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
        return tile(filter.title, icon: icon, detail: smart && !model.resultsReady(filter) ? Text(LocalizedStringKey(filter.requiresDetailedScan ? "Detailed scan needed" : "Tap to scan")) : Text("\(model.count(filter)) items")) {
            chooseFilter(filter, group: [.similar, .verifiedPhotos, .verifiedVideos].contains(filter))
        }
    }
    private func tile(_ title: LocalizedStringKey, icon: String, detail: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            DustletTile(title: title, symbol: icon, detail: detail)
        }.buttonStyle(DustletPressStyle()).accessibilityElement(children: .combine)
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(model.remaining.count) left").font(.title2.bold()).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer()
                Button { filterSelection = nil; showFilters = true } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "line.3.horizontal.decrease.circle.fill").font(.headline)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Filters").font(.caption.weight(.semibold))
                            Text(model.filter.title).font(.caption2).lineLimit(1)
                        }
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                    }.foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 9)
                        .background(DustletBrand.indigo, in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(DustletPressStyle()).accessibilityLabel("Filters")

            }
            ProgressView(value: Double(model.reviewedCount), total: Double(max(1, model.filtered.count)))
            if let progress = model.scanProgress {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles").foregroundStyle(DustletBrand.indigo)
                    ProgressView(value: progress).tint(DustletBrand.indigo)
                    Text(progress.formatted(.percent.precision(.fractionLength(0)))).font(.caption.monospacedDigit())
                    Button { swipeMode = false } label: { Image(systemName: "info.circle") }.accessibilityLabel("Scan details")
                }.font(.caption).padding(8).dustletSurface()
            }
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
                Section {
                    DustletModuleHeader(symbol: "chart.bar.xaxis", title: "Activity", subtitle: "Follow your review progress and cleanup history.")
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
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
                Section {
                    DustletModuleHeader(symbol: "gearshape", title: "Settings", subtitle: "Make Dustlet work the way you like.")
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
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
                Section {
                    Toggle("Automatically load iCloud previews", isOn: $autoLoadCloudPreviews)
                } header: {
                    Text("iCloud")
                } footer: {
                    Text("On by default: visible photos and videos can load from iCloud. Turn off for a local-only review; you can still load individual items manually. A small rolling preview buffer prepares upcoming cards. Gallery scans never download from iCloud.")
                }
                Section("Privacy controls") {
                    Button { personal = true } label: { Label("Personal intelligence", systemImage: "brain") }
                    Button { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } } label: { Label("Manage permissions", systemImage: "hand.raised") }
                }
                Section {
                    Button {
                        UIPasteboard.general.string = CardImageCache.shared.report()
                    } label: { Label("Copy swipe performance report", systemImage: "waveform.path.ecg") }
                } footer: {
                    Text("Copies anonymous preview buffer statistics to the clipboard. No photo names or identifiers are included.")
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
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.5.13")
                }
                Section("Privacy") {
                    Text("No account, ads or analytics. Processing stays on your device. Apple Photos may download iCloud previews; exported copies and backups are shared only when you choose.")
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
