import SwiftUI
import UIKit

struct DustletHeroBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false
    var body: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [DustletBrand.indigo, Color(red: 0.23, green: 0.27, blue: 0.68)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.08)).frame(width: 160).offset(x: settled || reduceMotion ? 48 : 70, y: -65)
            Circle().fill(.white.opacity(0.12)).frame(width: 42).offset(x: settled || reduceMotion ? -26 : 8, y: 20)
            Circle().fill(.white.opacity(0.18)).frame(width: 12).offset(x: settled || reduceMotion ? -74 : -45, y: 18)
        }.accessibilityHidden(true)
            .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.55)) { settled = true } }
    }
}
struct DustletGlyph: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol).font(.system(size: 21, weight: .semibold))
            .foregroundStyle(DustletBrand.indigo)
            .frame(width: 46, height: 46)
            .background(DustletBrand.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 15))
            .accessibilityHidden(true)
    }
}
struct DustletTile: View {
    let title: LocalizedStringKey
    let symbol: String
    let detail: Text
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                DustletGlyph(symbol: symbol)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            Text(title).font(.headline).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
            detail.font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(15).frame(maxWidth: .infinity, minHeight: 124, alignment: .leading).dustletSurface()
    }
}
struct DustletModuleHeader: View {
    let symbol: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol).font(.system(size: 28, weight: .semibold)).accessibilityHidden(true)
            Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.93)).fixedSize(horizontal: false, vertical: true)
        }.foregroundStyle(.white).padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(DustletHeroBackground()).clipShape(RoundedRectangle(cornerRadius: 24))
    }
}
struct DustletPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
extension View {
    func dustletSurface() -> some View {
        self.background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Color.primary.opacity(0.06), lineWidth: 1).allowsHitTesting(false) }
    }
    func dustletBackground() -> some View {
        self.background(Color(uiColor: .systemGroupedBackground))
    }
}
