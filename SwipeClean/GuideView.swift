import SwiftUI

struct GuideView: View {
    var swipeOnly: Bool
    var completeGuide = false
    var finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("SwipeClean.reverse") private var reverse = false
    @State private var page = 0
    private var slides: [(String, LocalizedStringKey, LocalizedStringKey)] {
        let gestures: [(String, LocalizedStringKey, LocalizedStringKey)] = [
            (reverse ? "arrow.left.circle.fill" : "arrow.right.circle.fill", "Keep a photo", reverse ? "Swipe left or tap the checkmark to keep the current item." : "Swipe right or tap the checkmark to keep the current item."),
            (reverse ? "arrow.right.circle.fill" : "arrow.left.circle.fill", "Mark for deletion", reverse ? "Swipe right or tap the cross. Nothing is deleted yet." : "Swipe left or tap the cross. Nothing is deleted yet."),
            ("heart.fill", "Add to favorites", "Swipe up to favorite the current item without moving to the next photo."),
            ("heart.slash", "Remove from favorites", "Swipe down to remove the favorite. The photo stays on screen."),
            ("arrow.uturn.backward", "Undo and preview", "Undo the last decision. Double-tap the photo or use Full screen to zoom. Swipe down at normal zoom to close."),
            ("archivebox", "Compress large files", "Use Media Studio for batch tools, or compress a file directly in the Large files review queue."),
            ("trash", "Review before deleting", "The review button opens your deletion list. Restore items or continue to the iOS confirmation.")
        ]
        let home: [(String, LocalizedStringKey, LocalizedStringKey)] = [
            ("sparkles", "Meet Dustlet", "A little less. A lot more."),
            ("square.grid.2x2", "Everything in order", "Organize photos, contacts, calendars and reminders in one place."),
            ("hand.raised", "You're in control", "Review suggestions and confirm changes yourself. Permissions are requested only when needed."),
            ("lock.shield", "Private by design", "Processing stays on your device, without an account, ads or analytics."),
            ("brain", "Smarter over time", "Optional local learning helps you create personalized cleanup plans. Nothing is deleted automatically."),
            ("slider.horizontal.3", "Make it yours", "Choose your appearance, language and swipe preferences in Settings. Explore your cleanup progress in Activity.")
        ]
        return completeGuide ? home + gestures : (swipeOnly ? gestures : home)
    }
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("\(page + 1) / \(slides.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button("Skip", action: finish)
            }.padding(.horizontal, 22).padding(.top, 12)
            ProgressView(value: Double(page + 1), total: Double(slides.count)).padding(.horizontal, 22)
            TabView(selection: $page) {
                ForEach(slides.indices, id: \.self) { i in
                    ScrollView {
                        VStack(spacing: 24) {
                            ZStack {
                                DustletHeroBackground().clipShape(RoundedRectangle(cornerRadius: 36))
                                if i == 0 && !swipeOnly {
                                    Image("DustletMark").resizable().scaledToFit().frame(width: 92, height: 92)
                                        .clipShape(RoundedRectangle(cornerRadius: 23))
                                } else {
                                    Image(systemName: slides[i].0).font(.system(size: 64, weight: .medium)).foregroundStyle(.white)
                                }
                            }.frame(height: 190).accessibilityHidden(true)
                            Text(slides[i].1).font(.largeTitle.bold()).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                            Text(slides[i].2).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }.padding(24)
                    }.tag(i)
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 12) {
                if page > 0 {
                    Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { page -= 1 } } label: { Image(systemName: "chevron.backward").frame(width: 44, height: 44) }
                        .buttonStyle(.bordered).accessibilityLabel("Back")
                }
                Button {
                    if page == slides.count - 1 { finish() }
                    else { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { page += 1 } }
                } label: { Text(page == slides.count - 1 ? "Get started" : "Continue").frame(maxWidth: .infinity).padding(10) }
                    .buttonStyle(.borderedProminent)
            }.padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dustletBackground()
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
        .interactiveDismissDisabled()
    }
}
