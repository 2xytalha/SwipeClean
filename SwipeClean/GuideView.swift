import SwiftUI

struct GuideView: View {
    var swipeOnly: Bool
    var completeGuide = false
    var finish: () -> Void
    @State private var page = 0
    private var slides: [(String, LocalizedStringKey, LocalizedStringKey)] {
        let gestures: [(String, LocalizedStringKey, LocalizedStringKey)] = [
            ("arrow.right.circle.fill", "Keep a photo", "Swipe right or tap the checkmark to keep the current item."),
            ("arrow.left.circle.fill", "Mark for deletion", "Swipe left or tap the cross. Nothing is deleted yet."),
            ("heart.fill", "Add to favorites", "Swipe up to favorite the current item without moving to the next photo."),
            ("heart.slash", "Remove from favorites", "Swipe down to remove the favorite. The photo stays on screen."),
            ("arrow.uturn.backward", "Undo and preview", "Undo the last decision. Double-tap the photo or use Full screen to zoom. Swipe down at normal zoom to close."),
            ("archivebox", "Compress large files", "Compression is available only in Large files. Choose whether to keep the original or mark it for deletion after saving a copy."),
            ("trash", "Review before deleting", "The review button opens your deletion list. Restore items or continue to the iOS confirmation.")
        ]
        let home: [(String, LocalizedStringKey, LocalizedStringKey)] = [
            ("sparkles", "Welcome to SwipeClean", "Make space for what matters."),
            ("square.grid.2x2", "Smart cleaning", "Choose a category on Home to open its own swipe queue. Similarity and blur suggestions are not automatic deletions."),
            ("chart.bar.xaxis", "Your statistics", "The Statistics tab shows review progress, deleted items and cleanup history.")
        ]
        return completeGuide ? home + gestures : (swipeOnly ? gestures : home)
    }
    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("\(page + 1) / \(slides.count)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Skip", action: finish)
            }.padding()
            TabView(selection: $page) {
                ForEach(slides.indices, id: \.self) { i in
                    VStack(spacing: 24) {
                        Image(systemName: slides[i].0).font(.system(size: 72, weight: .medium)).foregroundStyle(Color.accentColor)
                            .frame(width: 150, height: 150).background(.thinMaterial, in: Circle())
                        Text(slides[i].1).font(.largeTitle.bold()).multilineTextAlignment(.center)
                        Text(slides[i].2).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.padding(28).tag(i)
                }
            }.tabViewStyle(.page(indexDisplayMode: .always))
            Button {
                if page == slides.count - 1 { finish() } else { withAnimation { page += 1 } }
            } label: { Text(page == slides.count - 1 ? "Get started" : "Continue").frame(maxWidth: .infinity).padding(12) }
                .buttonStyle(.borderedProminent).padding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .presentationBackground(Color(uiColor: .systemBackground))
        .interactiveDismissDisabled()
    }
}
