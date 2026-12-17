import SwiftUI
import LocalAuthentication
import UIKit

@MainActor
final class AppLock: ObservableObject {
    private static let key = "Dustlet.appLock"
    private static let delayKey = "Dustlet.lockDelay"
    @Published private(set) var enabled: Bool
    @Published private(set) var delay: Int
    @Published private(set) var locked: Bool
    @Published private(set) var busy = false
    @Published private(set) var failed = false
    private var attempt: LAContext?
    private var departed: ContinuousClock.Instant?
    private var cover: UIWindow?
    private weak var primary: UIWindow?
    private var previousAccessibility = false

    init() {
        let defaults = UserDefaults.standard
        let on = defaults.bool(forKey: Self.key)
        enabled = on
        locked = on
        let seconds = defaults.integer(forKey: Self.delayKey)
        delay = [60,300,900].contains(seconds) ? seconds : 0
    }

    func change(_ value: Bool) {
        guard value != enabled, !locked else { return }
        verify("Confirm your Dustlet lock settings") {
            UserDefaults.standard.set(value, forKey: Self.key)
            self.enabled = value
            self.departed = nil
            if !value { self.removeCover() }
        }
    }

    func changeDelay(_ value: Int) {
        guard enabled, !locked, value != delay else { return }
        verify("Confirm your Dustlet lock settings") {
            UserDefaults.standard.set(value, forKey: Self.delayKey)
            self.delay = value
        }
    }

    func unlock() {
        guard locked else { return }
        verify("Unlock Dustlet") {
            self.locked = false
            self.departed = nil
            if UIApplication.shared.applicationState == .active { self.removeCover() }
        }
    }

    private func verify(_ reason: String, success: @escaping @MainActor () -> Void) {
        guard !busy, UIApplication.shared.applicationState == .active else { return }
        failed = false
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            failed = true
            return
        }
        busy = true
        attempt = context
        Task { @MainActor in
            let ok = (try? await context.evaluatePolicy(.deviceOwnerAuthentication,
                localizedReason: AppLanguage.localized(reason))) == true
            guard self.attempt === context else { return }
            self.attempt = nil
            self.busy = false
            if ok { success() } else { self.failed = true }
        }
    }

    // A separate opaque window also covers sheets and full-screen previews.
    func obscure(_ scene: UIWindowScene) {
        guard enabled, cover == nil else { return }
        let window = UIWindow(windowScene: scene)
        primary = scene.windows.first(where: { $0.isKeyWindow })
        previousAccessibility = primary?.accessibilityElementsHidden ?? false
        primary?.accessibilityElementsHidden = true
        window.windowLevel = .alert + 1
        window.backgroundColor = .systemBackground
        let host = UIHostingController(rootView: LockScreen(lock: self))
        host.view.backgroundColor = .systemBackground
        host.view.accessibilityViewIsModal = true
        window.rootViewController = host
        cover = window
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
    }

    func background(_ scene: UIWindowScene) {
        attempt?.invalidate()
        attempt = nil
        busy = false
        failed = false
        guard enabled else { return }
        obscure(scene)
        if departed == nil { departed = .now }
        if delay == 0 { locked = true }
    }

    func resume(_ scene: UIWindowScene) {
        if enabled, let departed, departed.duration(to: .now) >= .seconds(delay) {
            locked = true
        }
        departed = nil
        if locked { obscure(scene) } else { removeCover() }
    }

    private func removeCover() {
        guard let cover else { return }
        primary?.accessibilityElementsHidden = previousAccessibility
        cover.isHidden = true
        cover.rootViewController = nil
        primary?.makeKey()
        self.cover = nil
        primary = nil
    }
}

struct LockScreen: View {
    @ObservedObject var lock: AppLock
    @AppStorage("SwipeClean.language") private var language = "system"
    @AppStorage("appearance") private var appearance = "system"
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.shield.fill").font(.system(size: 58))
                .foregroundStyle(DustletBrand.indigo).accessibilityHidden(true)
            Text(verbatim: "Dustlet").font(.largeTitle.bold())
            if lock.locked {
                Button { lock.unlock() } label: {
                    Label("Unlock Dustlet", systemImage: "lock.open")
                        .padding(.horizontal, 12).padding(.vertical, 6)
                }.buttonStyle(.borderedProminent).disabled(lock.busy)
                if lock.failed { Text("Could not verify your identity. Try again or check your device passcode settings.").font(.footnote) }
            }
        }
        .multilineTextAlignment(.center).padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .tint(DustletBrand.indigo)
        .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
        .environment(\.locale, AppLanguage.locale(language))
        .environment(\.layoutDirection, AppLanguage.isRTL(language) ? .rightToLeft : .leftToRight)
    }
}

struct LockSettings: View {
    @EnvironmentObject private var lock: AppLock
    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { lock.enabled }, set: { lock.change($0) })) {
                Label("App lock", systemImage: "lock.shield")
            }
            if lock.enabled {
                Picker("Lock after leaving", selection: Binding(get: { lock.delay }, set: { lock.changeDelay($0) })) {
                    Text("Immediately").tag(0)
                    Text("1 minute").tag(60)
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                }
            }
            if lock.failed && !lock.locked {
                Text("Could not verify your identity. Try again or check your device passcode settings.").font(.footnote).foregroundStyle(.secondary)
            }
        } header: { Text("Security and privacy") } footer: {
            Text("Use Face ID, Touch ID or your device passcode. App lock also hides previews in the app switcher.")
        }.disabled(lock.busy)
    }
}
