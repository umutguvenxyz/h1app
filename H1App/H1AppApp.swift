import SwiftUI
import WidgetKit
import UserNotifications

/// Uygulama ön plandayken bildirimleri banner olarak göster.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

@main
struct H1AppApp: App {
    @State private var appState = AppState()
    @State private var bookmarks = BookmarkStore()
    @State private var directory = ProgramDirectory()
    @State private var follows = FollowStore()

    init() {
        // Profil resimleri vb. için kalıcı görsel önbelleği (AsyncImage URLCache.shared kullanır).
        URLCache.shared = URLCache(memoryCapacity: 30 * 1024 * 1024, diskCapacity: 150 * 1024 * 1024)
        UIKitTint.apply()
        CountryHackers.migrateIfNeeded()
        // App açıkken gelen bildirimler de görünsün (varsayılan olarak iOS bunları gizler).
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(bookmarks)
                .environment(directory)
                .environment(follows)
        }
        // Arka plan yenilemesi: raporlarını kontrol et, değişiklik varsa bildirim gönder.
        .backgroundTask(.appRefresh(Watchers.taskID)) {
            await Watchers.runAll()
            Watchers.schedule()
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var app
    @Environment(ProgramDirectory.self) private var directory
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
                    ProgramsView()
                        .tabItem { Label(L("Programlar"), systemImage: "scope") }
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
        // Program listesi (logolar için): önbellekten yükle, eskiyse arka planda tazele.
        .task(id: app.credentials?.username) {
            guard let user = app.credentials?.username, let api = app.api else {
                directory.clear()
                return
            }
            await directory.restore(user: user)
            if directory.isStale {
                let dir = directory
                await Task { await dir.load(api: api) }.value
            }
        }
        .onChange(of: accent) { _, _ in UIKitTint.apply() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                if lockEnabled { locked = true }
                Watchers.schedule()
            }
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
