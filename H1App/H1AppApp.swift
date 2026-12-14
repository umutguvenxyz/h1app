import SwiftUI
import WidgetKit

@main
struct H1AppApp: App {
    @State private var appState = AppState()
    @State private var bookmarks = BookmarkStore()

    init() {
        // Profil resimleri vb. için kalıcı görsel önbelleği (AsyncImage URLCache.shared kullanır).
        URLCache.shared = URLCache(memoryCapacity: 30 * 1024 * 1024, diskCapacity: 150 * 1024 * 1024)
        UIKitTint.apply()
        CountryHackers.migrateIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(bookmarks)
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.theme) private var theme: AppTheme = .dark
    @AppStorage(SettingsKey.accent) private var accent: AccentChoice = .h1
    @AppStorage(SettingsKey.lock) private var lockEnabled = false
    @State private var locked = UserDefaults.standard.bool(forKey: SettingsKey.lock)
    @AppStorage(AppLanguage.key, store: AppLanguage.store) private var language = ""

    var body: some View {
        Group {
            if language.isEmpty {
                LanguagePickerView { chosen in
                    withAnimation { language = chosen.rawValue }
                }
            } else {
                main
                    .id(language)   // dil değişince bütün arayüzü yeniden kur
            }
        }
        .environment(\.locale, AppLanguage.current.locale)
        .preferredColorScheme(theme.scheme)
        .tint(accent.color)
        .onChange(of: language) { _, _ in WidgetCenter.shared.reloadAllTimelines() }
    }

    private var main: some View {
        ZStack {
            if app.api == nil {
                LoginView()
            } else {
                TabView {
                    ProfileView()
                        .tabItem { Label(L("Profil"), systemImage: "person.crop.circle") }
                    HacktivityView()
                        .tabItem { Label(L("Raporlar"), systemImage: "globe") }
                    SettingsView()
                        .tabItem { Label(L("Ayarlar"), systemImage: "gearshape") }
                }
            }

            if locked && lockEnabled && app.api != nil {
                LockView { withAnimation { locked = false } }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onAppear { UIKitTint.apply() }
        .onChange(of: accent) { _, _ in UIKitTint.apply() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && lockEnabled { locked = true }
        }
    }
}

struct LockView: View {
    let onUnlock: () -> Void
    @State private var failed = false

    var body: some View {
        ZStack {
            Rectangle().fill(.background).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                Text(L("H1 kilitli")).font(.title2.bold())
                if failed {
                    Text(L("Doğrulama başarısız")).font(.footnote).foregroundStyle(.secondary)
                }
                Button {
                    Task { await unlock() }
                } label: {
                    Label(LF("%@ ile aç", "\(Biometrics.label)"), systemImage: "faceid")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .task { await unlock() }
    }

    private func unlock() async {
        if await Biometrics.authenticate(reason: L("H1 uygulamasının kilidini aç")) {
            onUnlock()
        } else {
            failed = true
        }
    }
}
