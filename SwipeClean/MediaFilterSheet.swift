import SwiftUI

struct MediaFilterSheet: View {
    @ObservedObject var model: LibraryModel
    let selected: (MediaFilter) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var showCloudWarning = false
    private let cloudWarningTitle: LocalizedStringKey = "iCloud loading warning"
    private let cloudWarningMessage: LocalizedStringKey = "Older photos and videos may be stored only in iCloud. Loading them on demand in this order can cause delays or stuttering, even on a fast internet connection."

    private var orderMenu: some View {
        Menu {
            Picker("Sort order", selection: $model.order) {
                ForEach(MediaOrder.allCases) { order in
                    if order == .oldest {
                        Label(order.title, systemImage: "exclamationmark.triangle.fill").tag(order)
                    } else {
                        Text(order.title).tag(order)
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text("Sort order").foregroundStyle(.primary)
                Spacer(minLength: 8)
                HStack(spacing: 5) {
                    if model.order == .oldest {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                    }
                    Text(model.order.title)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .multilineTextAlignment(.trailing)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Sort order"))
        .accessibilityValue(Text(model.order.title))
    }

    private var cloudWarning: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(cloudWarningTitle, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
            Text(cloudWarningMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private struct Group {
        let title: LocalizedStringKey
        let color: Color
        let items: [(MediaFilter, String)]
    }
    private var groups: [Group] {
        [
            Group(title: "Library", color: DustletBrand.indigo, items: [(.all,"square.stack"),(.photos,"photo"),(.videos,"video"),(.large,"externaldrive"),(.screenshots,"iphone"),(.recordings,"record.circle")]),
            Group(title: "Similar and identical", color: .teal, items: [(.similar,"photo.stack"),(.duplicates,"square.on.square"),(.editedSimilar,"crop"),(.similarVideos,"film.stack"),(.duplicateVideos,"rectangle.on.rectangle"),(.verifiedPhotos,"checkmark.shield"),(.verifiedVideos,"checkmark.shield.fill")]),
            Group(title: "Photo quality", color: .orange, items: [(.bestShots,"star"),(.blurry,"camera.filters"),(.dark,"moon"),(.overexposed,"sun.max"),(.closedEyes,"eye.slash"),(.accidental,"camera.metering.unknown")]),
            Group(title: "Special formats", color: .purple, items: [(.raw,"camera.aperture"),(.livePhotos,"livephoto"),(.bursts,"square.stack.3d.up")])
        ]
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    DustletModuleHeader(symbol: "line.3.horizontal.decrease.circle", title: "Filters", subtitle: "Choose a category or refine the current review.")
                    VStack(alignment: .leading, spacing: 12) {
                        orderMenu
                        if model.order == .oldest {
                            cloudWarning
                        }
                        Divider()
                        Picker("Month", selection: $model.month) {
                            Text("All months").tag(nil as String?)
                            ForEach(model.months, id: \.self) { month in Text(model.monthLabel(month, locale: locale)).tag(Optional(month)) }
                        }
                        if model.albumID != nil || model.burstID != nil {
                            Button("Clear album or burst filter") { model.select(.all) }.buttonStyle(.bordered)
                        }
                    }.padding(16).dustletSurface()
                    if model.filter == .personal { Label("Personal review", systemImage: "brain").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(groups.indices, id: \.self) { index in
                        let group = groups[index]
                        Text(group.title).font(.headline).accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: dynamicType.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(group.items.indices, id: \.self) { itemIndex in
                                let item = group.items[itemIndex]
                                Button { selected(item.0) } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Image(systemName: item.1).font(.headline).foregroundStyle(group.color)
                                            Spacer()
                                            if model.filter == item.0 { Image(systemName: "checkmark.circle.fill").foregroundStyle(group.color) }
                                        }
                                        Text(item.0.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                                        if !model.resultsReady(item.0) {
                                            Text(LocalizedStringKey(model.scanProgress != nil ? "Scanning…" : item.0.requiresDetailedScan ? "Detailed scan needed" : "Tap to scan")).font(.caption).foregroundStyle(.secondary)
                                        } else { Text("\(model.count(item.0)) items").font(.caption).foregroundStyle(.secondary) }
                                    }.padding(13).frame(maxWidth: .infinity, minHeight: 91, alignment: .leading)
                                        .background(group.color.opacity(model.filter == item.0 ? 0.16 : 0.07), in: RoundedRectangle(cornerRadius: 18))
                                        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(group.color.opacity(model.filter == item.0 ? 0.65 : 0.12), lineWidth: 1) }
                                }.buttonStyle(DustletPressStyle()).accessibilityAddTraits(model.filter == item.0 ? .isSelected : [])
                            }
                        }
                    }
                }.padding(18)
            }.dustletBackground().navigationTitle("Filters").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
                .onChange(of: model.order) { _, newOrder in
                    if newOrder == .oldest { showCloudWarning = true }
                }
                .alert(Text(cloudWarningTitle), isPresented: $showCloudWarning) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(cloudWarningMessage)
                }
        }
    }
}
