import SwiftUI

@main
struct SwipeCleanApp: App {
    @StateObject private var model = LibraryModel()
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("SwipeClean.language") private var language = "system"
    @AppStorage("SwipeClean.icon") private var iconTheme = "Pearl"
    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .id(language + "|" + iconTheme + "|" + appearance)
                .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
                .environment(\.locale, AppLanguage.locale(language))
                .environment(\.layoutDirection, AppLanguage.isRTL(language) ? .rightToLeft : .leftToRight)
                .accentColor((IconTheme(rawValue: iconTheme) ?? .Pearl).accent)
                .tint((IconTheme(rawValue: iconTheme) ?? .Pearl).accent)
        }
    }
}
enum AppLanguage {
    struct Option { let code: String; let name: String }
    static let options = [Option(code:"system",name:"System / Otomatik"),Option(code:"tr",name:"Türkçe"),Option(code:"en",name:"English"),Option(code:"zh-Hans",name:"简体中文"),Option(code:"ja",name:"日本語"),Option(code:"ar",name:"العربية"),Option(code:"de",name:"Deutsch"),Option(code:"es",name:"Español"),Option(code:"pt-BR",name:"Português (Brasil)"),Option(code:"fr",name:"Français"),Option(code:"hi",name:"हिन्दी"),Option(code:"id",name:"Bahasa Indonesia"),Option(code:"ru",name:"Русский")]
    static func locale(_ code: String) -> Locale { code == "system" ? .autoupdatingCurrent : Locale(identifier: code) }
    static func localized(_ key: String) -> String {
        let selected = UserDefaults.standard.string(forKey: "SwipeClean.language") ?? "system"
        if selected != "system", let path = Bundle.main.path(forResource: selected, ofType: "lproj"), let bundle = Bundle(path: path) { return bundle.localizedString(forKey: key, value: key, table: nil) }
        return Bundle.main.localizedString(forKey: key, value: key, table: nil)
    }
    static func isRTL(_ code: String) -> Bool { locale(code).language.characterDirection == .rightToLeft }
}
enum IconTheme: String, CaseIterable, Identifiable {
    case Pearl, Ocean, Lavender, Graphite, Amber, Rose, Emerald, Ruby
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self { case .Pearl: "Pearl"; case .Ocean: "Ocean"; case .Lavender: "Lavender"; case .Graphite: "Graphite"; case .Amber: "Amber"; case .Rose: "Rose"; case .Emerald: "Emerald"; case .Ruby: "Ruby" }
    }
    var accent: Color {
        switch self {
        case .Pearl: Color(red: 0.00, green: 0.56, blue: 0.48)
        case .Ocean: Color(red: 0.13, green: 0.47, blue: 0.88)
        case .Lavender: Color(red: 0.53, green: 0.36, blue: 0.88)
        case .Graphite: Color(red: 0.43, green: 0.55, blue: 0.62)
        case .Amber: Color(red: 0.78, green: 0.37, blue: 0.10)
        case .Rose: Color(red: 0.79, green: 0.23, blue: 0.46)
        case .Emerald: Color(red: 0.13, green: 0.53, blue: 0.27)
        case .Ruby: Color(red: 0.77, green: 0.19, blue: 0.24)
        }
    }
}
