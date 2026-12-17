import SwiftUI

@main
struct DustletApp: App {
    @StateObject private var lock = AppLock()
    @State private var entered = false
    @StateObject private var model = LibraryModel()
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("SwipeClean.language") private var language = "system"
    var body: some Scene {
        WindowGroup {
            Group {
                if entered || !lock.locked {
                    ContentView(model: model)
                        .environmentObject(lock)
                        .onAppear { entered = true }
                } else {
                    LockScreen(lock: lock)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { note in
                if let scene = note.object as? UIWindowScene { lock.obscure(scene) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didEnterBackgroundNotification)) { note in
                if let scene = note.object as? UIWindowScene { lock.background(scene) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didActivateNotification)) { note in
                if let scene = note.object as? UIWindowScene { lock.resume(scene) }
            }
                .id(language + "|" + appearance)
                .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
                .environment(\.locale, AppLanguage.locale(language))
                .environment(\.layoutDirection, AppLanguage.isRTL(language) ? .rightToLeft : .leftToRight)
                .accentColor(DustletBrand.indigo)
                .tint(DustletBrand.indigo)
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
enum DustletBrand {
    static let indigo = Color(red: 72.0/255, green: 86.0/255, blue: 217.0/255)
}
